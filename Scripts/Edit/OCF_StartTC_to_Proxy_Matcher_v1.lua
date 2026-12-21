-- Match OCF Start TC to Proxy via Comments - Lua

pm = resolve:GetProjectManager()
proj = pm:GetCurrentProject()
mp = proj:GetMediaPool()

folder = mp:GetCurrentFolder()
clips = folder:GetClipList()

proxyGroups = {}
sourceGroups = {}

--------------------------------------------------
-- Helpers
--------------------------------------------------

function stem(name)

    if name == nil then
        return ""
    end

    return string.lower(
        string.gsub(name, "%.%w+$", "")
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

    table.insert(group[key], clip)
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

for k, clip in pairs(clips) do

    if type(k) ~= "number" then
        goto continue
    end

    local comments =
        clip:GetClipProperty("Comments")
        or ""

    local clipName =
        clip:GetClipProperty("Clip Name")
        or clip:GetName()

    local key = stem(clipName)

    if contains(comments, "PROXY") then

        addToGroup(
            proxyGroups,
            key,
            clip
        )

    elseif contains(comments, "OCF") then

        addToGroup(
            sourceGroups,
            key,
            clip
        )
    end

    ::continue::
end

--------------------------------------------------
-- Sync Start TC
--------------------------------------------------

local updated = 0
local missing = 0
local failed = 0
local ambiguous = 0

for clipName, proxies in pairs(proxyGroups) do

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

        for _, proxy in ipairs(proxies) do
            markProblem(proxy)
        end

        missing = missing + 1

        goto continueGroup
    end

    --------------------------------------------------
    -- Unique name match
    --------------------------------------------------

    if #proxies == 1
    and #sources == 1 then

        local proxy = proxies[1]
        local source = sources[1]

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

            failed = failed + 1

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
        -- Match by Frames
        --------------------------------------------------

        local sourceByFrames = {}

        for _, source
        in ipairs(sources) do

            local frames =
                tostring(
                    source:GetClipProperty(
                        "Frames"
                    )
                )

            if sourceByFrames[
                frames
            ] == nil then

                sourceByFrames[
                    frames
                ] = {}
            end

            table.insert(
                sourceByFrames[
                    frames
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
                    )
                )

            local matches =
                sourceByFrames[
                    frames
                ]

            if matches == nil then

                print(
                    "NO FRAME MATCH: "
                    .. clipName
                    .. " ("
                    .. frames
                    .. ")"
                )

                markProblem(proxy)

                missing =
                    missing + 1

            elseif #matches > 1 then

                print(
                    "AMBIGUOUS: "
                    .. clipName
                    .. " ("
                    .. frames
                    .. ")"
                )

                markProblem(proxy)

                for _, source
                in ipairs(matches) do
                    markProblem(source)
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
                        .. " ["
                        .. frames
                        .. "]"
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
                            .. " ["
                            .. frames
                            .. "] -> "
                            .. tc
                        )

                        updated =
                            updated + 1

                    else

                        print(
                            "FAILED: "
                            .. clipName
                            .. " ["
                            .. frames
                            .. "]"
                        )

                        markProblem(source)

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
print("Updated   : " .. updated)
print("Failed    : " .. failed)
print("Missing   : " .. missing)
print("Ambiguous : " .. ambiguous)
print("================================")
