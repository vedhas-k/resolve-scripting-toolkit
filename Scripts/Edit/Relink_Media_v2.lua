-- Relink Media LUA v2

----------------------------------------------------------------------
-- Resolve Automatic Offline Media Relinker
-- Resolve Studio 20.x
--
-- Searches entire Media Pool
-- Matches Offline clips against Online clips using:
--
--   Clip Name
--   Start TC
--   End TC
--   Duration
--   Frames
--   Format
--   Video Codec
--
-- Uses matching Online clip's directory and
-- calls MediaPool:RelinkClips()
----------------------------------------------------------------------

resolve = Resolve()

if not resolve then
    print("Resolve unavailable")
    return
end

local project =
    resolve:GetProjectManager():GetCurrentProject()

if not project then
    print("No project open")
    return
end

local mp =
    project:GetMediaPool()

local root =
    mp:GetRootFolder()

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function getDirectory(path)

    if not path then
        return nil
    end

    return path:match("^(.*)[/\\][^/\\]+$")
end

local function keyFromProps(p)

    return table.concat({

        tostring(p["Clip Name"] or ""),
        tostring(p["Start TC"] or ""),
        tostring(p["End TC"] or ""),
        tostring(p["Duration"] or ""),
        tostring(p["Frames"] or ""),
        tostring(p["Format"] or ""),
        tostring(p["Video Codec"] or "")

    },"|")

end

----------------------------------------------------------------------
-- Build clip lists
----------------------------------------------------------------------

local onlineIndex = {}

local offlineClips = {}

local totalClips = 0
local onlineCount = 0
local offlineCount = 0

----------------------------------------------------------------------
-- Recursive scan
----------------------------------------------------------------------

local function scanFolder(folder)

    local clips = folder:GetClipList()

    if clips then

        for _,clip in ipairs(clips) do

            totalClips = totalClips + 1

            local p =
                clip:GetClipProperty()

            local status =
                tostring(
                    p["Online Status"] or ""
                )

            local key =
                keyFromProps(p)

            ----------------------------------------------------------
            -- ONLINE
            ----------------------------------------------------------

            if status == "Online" or
               status == "Original" then

                onlineCount =
                    onlineCount + 1

                onlineIndex[key] = {

                    clip = clip,
                    props = p

                }

            ----------------------------------------------------------
            -- OFFLINE
            ----------------------------------------------------------

            elseif status == "Offline" then

                offlineCount =
                    offlineCount + 1

                table.insert(
                    offlineClips,
                    {
                        clip = clip,
                        props = p,
                        key = key
                    }
                )

            end
        end
    end

    local subs =
        folder:GetSubFolderList()

    if subs then
        for _,sub in ipairs(subs) do
            scanFolder(sub)
        end
    end
end

----------------------------------------------------------------------
-- Scan Media Pool
----------------------------------------------------------------------

print("")
print("===================================================")
print("SCANNING MEDIA POOL")
print("===================================================")

scanFolder(root)

print("Total Clips :", totalClips)
print("Online      :", onlineCount)
print("Offline     :", offlineCount)

----------------------------------------------------------------------
-- Relink
----------------------------------------------------------------------

local relinked = 0
local unmatched = 0

print("")
print("===================================================")
print("RELINKING")
print("===================================================")

for _,entry in ipairs(offlineClips) do

    local offlineClip =
        entry.clip

    local offlineProps =
        entry.props

    local match =
        onlineIndex[entry.key]

    --------------------------------------------------------------
    -- Match found
    --------------------------------------------------------------

    if match then

        local onlinePath =
            match.props["File Path"]

        local folder =
            getDirectory(onlinePath)

        print("")
        print("-------------------------------------------")
        print("MATCH FOUND")
        print("-------------------------------------------")

        print(
            "Clip :",
            offlineProps["Clip Name"]
        )

        print(
            "Folder :",
            folder
        )

        local ok,result =
            pcall(function()

                return mp:RelinkClips(
                    {offlineClip},
                    folder
                )

            end)

        print(
            "Success :",
            ok
        )

        print(
            "Result  :",
            tostring(result)
        )

        if ok and result == true then
            relinked = relinked + 1
        end

    --------------------------------------------------------------
    -- No match
    --------------------------------------------------------------

    else

        unmatched =
            unmatched + 1

        print("")
        print("-------------------------------------------")
        print("NO MATCH")
        print("-------------------------------------------")

        print(
            offlineProps["Clip Name"]
        )

    end
end

----------------------------------------------------------------------
-- Summary
----------------------------------------------------------------------

print("")
print("===================================================")
print("SUMMARY")
print("===================================================")

print("Total Clips       :", totalClips)
print("Online Clips      :", onlineCount)
print("Offline Clips     :", offlineCount)
print("Relinked          :", relinked)
print("Unmatched         :", unmatched)

print("")
print("Finished.")
