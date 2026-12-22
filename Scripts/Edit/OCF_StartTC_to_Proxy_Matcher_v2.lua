-- Match OCF Start TC to Proxy via Comments - Lua v2

pm = resolve:GetProjectManager()
proj = pm:GetCurrentProject()
mp = proj:GetMediaPool()

proxyGroups = {}
sourceGroups = {}

--------------------------------------------------
-- Recursive Media Pool Scan
--------------------------------------------------

function collectClips(folder, clipList)

    local folderClips =
        folder:GetClipList()

    if folderClips ~= nil then

        for _, clip
        in pairs(folderClips) do

            table.insert(
                clipList,
                clip
            )
        end
    end

    local subFolders =
        folder:GetSubFolderList()

    if subFolders ~= nil then

        for _, subFolder
        in pairs(subFolders) do

            collectClips(
                subFolder,
                clipList
            )
        end
    end
end

local clips = {}

collectClips(
    mp:GetRootFolder(),
    clips
)

--------------------------------------------------
-- Helpers
--------------------------------------------------

function stem(name)

    if name == nil then
        return ""
    end

    return string.lower(
        string.gsub(
            name,
            "%.%w+$",
            ""
        )
    )
end

function contains(str, text)

    if str == nil then
        return false
    end

    return string.find(
        string.upper(str),
        string.upper(text),
        1,
        true
    ) ~= nil
end

function addToGroup(group, key, clip)

    if group[key] == nil then
        group[key] = {}
    end

    table.insert(
        group[key],
        clip
    )
end

function markProblem(clip)

    if clip ~= nil then

        clip:SetClipProperty(
            "Clip Color",
            "Apricot"
        )
    end
end

--------------------------------------------------
-- Build Groups
--------------------------------------------------

for _, clip in ipairs(clips) do

    local comments =
        clip:GetClipProperty(
            "Comments"
        ) or ""

    local clipName =
        clip:GetClipProperty(
            "Clip Name"
        ) or clip:GetName()

    local key =
        stem(clipName)

    if contains(
        comments,
        "PROXY"
    ) then

        addToGroup(
            proxyGroups,
            key,
            clip
        )

    elseif contains(
        comments,
        "OCF"
    ) then

        addToGroup(
            sourceGroups,
            key,
            clip
        )
    end
end

--------------------------------------------------
-- Sync Start TC
--------------------------------------------------

local updated = 0
local missing = 0
local failed = 0
local ambiguous = 0

for clipName, proxies
in pairs(proxyGroups) do

    local sources =
        sourceGroups[clipName]

    --------------------------------------------------
    -- No source clips found
    --------------------------------------------------

    if sources == nil then

        print(
            "NO MATCH: "
            .. clipName
        )

        for _, proxy
        in ipairs(proxies) do
            markProblem(proxy)
        end

        missing =
            missing + #proxies

        goto continueGroup
    end

    --------------------------------------------------
    -- Unique name match
    --------------------------------------------------

    if #proxies == 1
    and #sources == 1 then

        local proxy =
            proxies[1]

        local source =
            sources[1]

        local tc =
            proxy:GetClipProperty(
                "Start TC"
            )

        if tc == nil
        or tc == "" then

            print(
                "NO TC: "
                .. clipName
            )

            markProblem(proxy)

            failed =
                failed + 1

            goto continueGroup
        end

        local ok =
            source:SetClipProperty(
                "Start TC",
                tc
            )

        if ok then

            print(
                "UPDATED: "
                .. clipName
                .. " -> "
                .. tc
            )

            updated =
                updated + 1

        else

            print(
                "FAILED: "
                .. clipName
            )

            markProblem(source)

            failed =
                failed + 1
        end

    else

        --------------------------------------------------
        -- Duplicate names
        -- Match by Frames + FPS
        --------------------------------------------------

        local sourceByKey = {}

        for _, source
        in ipairs(sources) do

            local frames =
                tostring(
                    source:GetClipProperty(
                        "Frames"
                    ) or ""
                )

            local fps =
                tostring(
                    source:GetClipProperty(
                        "FPS"
                    ) or ""
                )

            local matchKey =
                frames
                .. "|"
                .. fps

            if sourceByKey[
                matchKey
            ] == nil then

                sourceByKey[
                    matchKey
                ] = {}
            end

            table.insert(
                sourceByKey[
                    matchKey
                ],
                source
            )
        end

        for _, proxy
        in ipairs(proxies) do

            local frames =
                tostring(
                    proxy:GetClipProperty(
                        "Frames"
                    ) or ""
                )

            local fps =
                tostring(
                    proxy:GetClipProperty(
                        "FPS"
                    ) or ""
                )

            local matchKey =
                frames
                .. "|"
                .. fps

            local matches =
                sourceByKey[
                    matchKey
                ]

            if matches == nil then

                print(
                    "NO MATCH: "
                    .. clipName
                    .. " Frames="
                    .. frames
                    .. " FPS="
                    .. fps
                )

                markProblem(proxy)

                missing =
                    missing + 1

            elseif #matches > 1 then

                print(
                    "AMBIGUOUS: "
                    .. clipName
                    .. " Frames="
                    .. frames
                    .. " FPS="
                    .. fps
                )

                markProblem(proxy)

                for _, source
                in ipairs(matches) do

                    markProblem(
                        source
                    )
                end

                ambiguous =
                    ambiguous + 1

            else

                local source =
                    matches[1]

                local tc =
                    proxy:GetClipProperty(
                        "Start TC"
                    )

                if tc == nil
                or tc == "" then

                    print(
                        "NO TC: "
                        .. clipName
                        .. " Frames="
                        .. frames
                        .. " FPS="
                        .. fps
                    )

                    markProblem(proxy)

                    failed =
                        failed + 1

                else

                    local ok =
                        source:SetClipProperty(
                            "Start TC",
                            tc
                        )

                    if ok then

                        print(
                            "UPDATED: "
                            .. clipName
                            .. " Frames="
                            .. frames
                            .. " FPS="
                            .. fps
                            .. " -> "
                            .. tc
                        )

                        updated =
                            updated + 1

                    else

                        print(
                            "FAILED: "
                            .. clipName
                            .. " Frames="
                            .. frames
                            .. " FPS="
                            .. fps
                        )

                        markProblem(
                            source
                        )

                        failed =
                            failed + 1
                    end
                end
            end
        end
    end

    ::continueGroup::
end

--------------------------------------------------
-- Summary
--------------------------------------------------

print("")
print("================================")
print("Total Clips : " .. #clips)
print("Updated     : " .. updated)
print("Failed      : " .. failed)
print("Missing     : " .. missing)
print("Ambiguous   : " .. ambiguous)
print("================================")
