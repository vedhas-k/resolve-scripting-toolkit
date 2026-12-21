-- Retime Detector LUA v1

----------------------------------------------------------------------
-- RESOLVE RETIME DETECTOR
--
-- Cross-platform Windows / macOS
--
-- Exports current timeline as FCP 7 XML.
-- Reads Time Remap information from XML.
-- Matches XML clip instances to Resolve TimelineItems.
-- Colors all retimed clips Brown.
----------------------------------------------------------------------

resolve = Resolve()

local project =
    resolve:GetProjectManager():GetCurrentProject()

if not project then
    print("ERROR: No project open.")
    return
end

local timeline =
    project:GetCurrentTimeline()

if not timeline then
    print("ERROR: No current timeline.")
    return
end

local COLOR = "Brown"

----------------------------------------------------------------------
-- Temporary path
----------------------------------------------------------------------

local sep =
    package.config:sub(1,1)

local tmp =
    os.getenv("TMPDIR")
    or os.getenv("TEMP")
    or os.getenv("TMP")

if not tmp or tmp == "" then
    tmp = sep == "\\" and "." or "/tmp"
end

tmp =
    tmp:gsub("[/\\]+$","")

math.randomseed(os.time())

local xmlPath =
    tmp ..
    sep ..
    "Resolve_Retime_" ..
    os.time() ..
    "_" ..
    math.random(100000,999999) ..
    ".xml"

local timelineStart =
    timeline:GetStartFrame()

----------------------------------------------------------------------
-- Header
----------------------------------------------------------------------

print("")
print("================================================")
print("RESOLVE RETIME DETECTOR")
print("================================================")
print("Timeline       :", timeline:GetName())
print("Timeline Start :", timelineStart)
print("================================================")
print("")

----------------------------------------------------------------------
-- Export
----------------------------------------------------------------------

local exportOK, exportResult =
    pcall(function()

        return timeline:Export(
            xmlPath,
            resolve.EXPORT_FCP_7_XML,
            resolve.EXPORT_NONE
        )

    end)

if not exportOK or exportResult ~= true then

    print("ERROR: XML export failed.")
    print("Result:", tostring(exportResult))

    os.remove(xmlPath)

    return
end

----------------------------------------------------------------------
-- Wait for file
----------------------------------------------------------------------

local function getFileSize(path)

    local f =
        io.open(path,"rb")

    if not f then
        return nil
    end

    local size =
        f:seek("end")

    f:close()

    return size
end

local fileSize = nil

for i = 1,40 do

    fileSize =
        getFileSize(xmlPath)

    if fileSize and fileSize > 512 then
        break
    end

    if sep == "\\" then
        os.execute(
            "ping -n 2 127.0.0.1 > NUL"
        )
    else
        os.execute(
            "sleep 0.25"
        )
    end
end

if not fileSize or fileSize <= 512 then

    print("ERROR: XML file was not created correctly.")
    print("Size:", tostring(fileSize))

    os.remove(xmlPath)

    return
end

print("XML Size:", fileSize, "bytes")

----------------------------------------------------------------------
-- Read XML
----------------------------------------------------------------------

local f =
    io.open(xmlPath,"rb")

if not f then

    print("ERROR: Cannot open XML.")

    os.remove(xmlPath)

    return
end

local chunks = {}

while true do

    local chunk =
        f:read(1024 * 1024)

    if not chunk then
        break
    end

    chunks[#chunks + 1] = chunk
end

f:close()

local xml =
    table.concat(chunks)

if not xml or #xml == 0 then

    print("ERROR: XML is empty.")

    os.remove(xmlPath)

    return
end

print("XML Read OK:", #xml, "characters")

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function getTag(block, tagName)

    return block:match(
        "<" .. tagName .. "[^>]*>(.-)</" ..
        tagName .. ">"
    )

end

----------------------------------------------------------------------
-- RETIMED EVENT DATABASE
----------------------------------------------------------------------

local retimed = {}

local xmlRetimeCount = 0

----------------------------------------------------------------------
-- Parse EVERY track
--
-- This accepts:
--
-- <track>
-- <track ...>
--
----------------------------------------------------------------------

local xmlTrack = 0

for trackBlock in xml:gmatch(
    "<track[^>]*>(.-)</track>"
) do

    xmlTrack = xmlTrack + 1

    --------------------------------------------------------------
    -- Parse clipitems
    --------------------------------------------------------------

    for clipBlock in trackBlock:gmatch(
        "<clipitem[^>]*>(.-)</clipitem>"
    ) do

        local name =
            getTag(
                clipBlock,
                "name"
            )

        local start =
            tonumber(
                getTag(
                    clipBlock,
                    "start"
                )
            )

        local finish =
            tonumber(
                getTag(
                    clipBlock,
                    "end"
                )
            )

        if name
        and start
        and finish then

            ------------------------------------------------------
            -- Find Time Remap
            ------------------------------------------------------

            if clipBlock:find(
                "<effectid>timeremap</effectid>",
                1,
                true
            ) then

                local speed =
                    clipBlock:match(
                        "<name>speed</name>.-<value>(.-)</value>"
                    )

                local reverse =
                    clipBlock:match(
                        "<name>reverse</name>.-<value>(.-)</value>"
                    )

                local variable =
                    clipBlock:match(
                        "<name>variablespeed</name>.-<value>(.-)</value>"
                    )

                local virtualKF =
                    clipBlock:find(
                        "speedvirtualkf",
                        1,
                        true
                    )

                local KFStart =
                    clipBlock:find(
                        "speedkfstart",
                        1,
                        true
                    )

                local KFEnd =
                    clipBlock:find(
                        "speedkfend",
                        1,
                        true
                    )

                local speedNumber =
                    tonumber(speed)

                local retime = false

                --------------------------------------------------
                -- Constant speed change
                --------------------------------------------------

                if speedNumber
                and math.abs(
                    speedNumber - 100
                ) > 0.0001 then

                    retime = true
                end

                --------------------------------------------------
                -- Reverse
                --------------------------------------------------

                if reverse == "TRUE" then
                    retime = true
                end

                --------------------------------------------------
                -- Variable speed
                --------------------------------------------------

                if variable == "1" then
                    retime = true
                end

                --------------------------------------------------
                -- Speed keyframes / ramps / freeze
                --------------------------------------------------

                if virtualKF
                or KFStart
                or KFEnd then

                    retime = true
                end

                --------------------------------------------------
                -- Store retime
                --------------------------------------------------

                if retime then

                    retimed[xmlTrack] =
                        retimed[xmlTrack] or {}

                    retimed[xmlTrack][start] =
                        retimed[xmlTrack][start] or {}

                    retimed[xmlTrack][start][finish] =
                        retimed[xmlTrack][start][finish] or {}

                    retimed[xmlTrack]
                           [start]
                           [finish]
                           [name] = {

                        speed = speed,
                        reverse = reverse,
                        variable = variable
                    }

                    xmlRetimeCount =
                        xmlRetimeCount + 1

                    print(
                        "XML RETIME:",
                        name,
                        "| Track:", xmlTrack,
                        "| Start:", start,
                        "| End:", finish,
                        "| Speed:", tostring(speed),
                        "| Reverse:", tostring(reverse),
                        "| Variable:", tostring(variable)
                    )
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- Scan Resolve timeline
----------------------------------------------------------------------

local timelineCount = 0
local matchedCount = 0
local unmatchedCount = 0

local matchedKeys = {}

local videoTracks =
    timeline:GetTrackCount("video")

for track = 1,videoTracks do

    local items =
        timeline:GetItemListInTrack(
            "video",
            track
        ) or {}

    for _,item in ipairs(items) do

        timelineCount =
            timelineCount + 1

        ----------------------------------------------------------
        -- Resolve absolute frame positions
        ----------------------------------------------------------

        local absStart =
            item:GetStart()

        local absEnd =
            item:GetEnd()

        local xmlStart =
            absStart - timelineStart

        local xmlEnd =
            absEnd - timelineStart

        local name =
            item:GetName()

        ----------------------------------------------------------
        -- Find corresponding XML event
        ----------------------------------------------------------

        local info =
            retimed[track]
            and retimed[track][xmlStart]
            and retimed[track][xmlStart][xmlEnd]
            and retimed[track][xmlStart][xmlEnd][name]

        if info then

            local key =
                track ..
                "|" ..
                xmlStart ..
                "|" ..
                xmlEnd ..
                "|" ..
                name

            if not matchedKeys[key] then

                matchedKeys[key] = true

                local colorOK,colorResult =
                    pcall(function()

                        return item:SetClipColor(
                            COLOR
                        )

                    end)

                matchedCount =
                    matchedCount + 1

                print("")
                print(
                    "COLORED:",
                    name
                )

                print(
                    "Track:",
                    track
                )

                print(
                    "Timeline:",
                    absStart,
                    "->",
                    absEnd
                )

                print(
                    "Speed:",
                    tostring(info.speed)
                )

                print(
                    "Reverse:",
                    tostring(info.reverse)
                )

                print(
                    "Color OK:",
                    tostring(colorOK)
                )

                print(
                    "Color Result:",
                    tostring(colorResult)
                )
            end
        end
    end
end

----------------------------------------------------------------------
-- Find unmatched XML retimes
----------------------------------------------------------------------

for track,trackData in pairs(retimed) do

    for startFrame,startData in pairs(trackData) do

        for endFrame,nameData in pairs(startData) do

            for name,_ in pairs(nameData) do

                local key =
                    track ..
                    "|" ..
                    startFrame ..
                    "|" ..
                    endFrame ..
                    "|" ..
                    name

                if not matchedKeys[key] then

                    unmatchedCount =
                        unmatchedCount + 1

                    print("")
                    print(
                        "UNMATCHED XML RETIME:"
                    )

                    print(
                        "Track:",
                        track
                    )

                    print(
                        "Clip:",
                        name
                    )

                    print(
                        "XML Start:",
                        startFrame
                    )

                    print(
                        "XML End:",
                        endFrame
                    )
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- Cleanup
----------------------------------------------------------------------

os.remove(xmlPath)

----------------------------------------------------------------------
-- Summary
----------------------------------------------------------------------

print("")
print("================================================")
print("RETIME SCAN COMPLETE")
print("================================================")

print(
    "Timeline Clips :",
    timelineCount
)

print(
    "XML Video Tracks:",
    xmlTrack
)

print(
    "XML Retimes    :",
    xmlRetimeCount
)

print(
    "Colored        :",
    matchedCount
)

print(
    "Unmatched      :",
    unmatchedCount
)

print(
    "Color          :",
    COLOR
)

print("================================================")
print("Finished.")
