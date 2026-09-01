--=====================================================================
-- RESOLVE RETIME DETECTOR — DRT VERSION
--
-- Cross-platform macOS / Windows
--
-- Purpose:
--   1. Export the CURRENT Resolve timeline as a native DRT.
--   2. Unpack the DRT and inspect its SeqContainer XML.
--   3. Identify the sequence container corresponding to the current
--      timeline by comparing its video-clip count to Resolve's live
--      timeline.
--   4. Read native MediaTimemapBA data.
--   5. A retimed clip is identified by Resolve's native Sm2TimeMap
--      keyed-dict representation rather than FCP XML timeremap effects.
--   6. Match DRT clips directly by:
--         track + timeline-relative start + timeline-relative end + name
--      eliminating the FCP XML -1 boundary problem.
--   7. Color every detected retimed clip Brown.
--   8. If a DRT retime genuinely cannot be matched, add a Cocoa marker
--      at the nearest available location for review.
--
-- Why DRT instead of FCP XML:
--   The supplied FF timeline contained 386 retime events. The DRT also
--   contains exactly 386 native Sm2TimeMap retimes. The 26 XML events that
--   had start/end=-1 map to concrete DRT clip boundaries.
--
-- DRT format note:
--   A DRT is a ZIP container holding SeqContainer/<uuid>.xml plus
--   project/media metadata. MediaTimemapBA has a compact identity form
--   and a keyed Sm2TimeMap form for retimed clips.
--=====================================================================

resolve = Resolve()

local projectManager = resolve:GetProjectManager()
local project = projectManager and projectManager:GetCurrentProject()

if not project then
    print("ERROR: No project open.")
    return
end

local timeline = project:GetCurrentTimeline()

if not timeline then
    print("ERROR: No current timeline.")
    return
end

local CLIP_COLOR = "Brown"
local MARKER_COLOR = "Cocoa"
local MARKER_PREFIX = "RETIME UNMATCHED — "

local sep = package.config:sub(1,1)
local isWindows = (sep == "\\")

local tmp =
    os.getenv("TMPDIR")
    or os.getenv("TEMP")
    or os.getenv("TMP")

if not tmp or tmp == "" then
    tmp = isWindows and "." or "/tmp"
end

tmp = tmp:gsub("[/\\]+$", "")

math.randomseed(os.time())
local nonce = tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))

local drtPath = tmp .. sep .. "Resolve_Retime_" .. nonce .. ".drt"
local unpackDir = tmp .. sep .. "Resolve_Retime_" .. nonce

local timelineStart = timeline:GetStartFrame()

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------

local function shellQuote(path)
    if isWindows then
        -- PowerShell single-quoted string escaping.
        return "'" .. tostring(path):gsub("'", "''") .. "'"
    end

    return "'" .. tostring(path):gsub("'", "'\\''") .. "'"
end

local function sleepBriefly()
    if isWindows then
        os.execute("ping -n 2 127.0.0.1 > NUL")
    else
        os.execute("sleep 0.25")
    end
end

local function getFileSize(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end

    local size = f:seek("end")
    f:close()
    return size
end

local function readFile(path)
    local f = io.open(path, "rb")

    if not f then
        return nil
    end

    local chunks = {}

    while true do
        local chunk = f:read(1024 * 1024)

        if not chunk then
            break
        end

        chunks[#chunks + 1] = chunk
    end

    f:close()
    return table.concat(chunks)
end

local function safeCall(fn)
    local ok, result = pcall(fn)
    return ok, result
end

local function normalizeName(value)
    if not value then
        return ""
    end

    -- DRT XML entities are normally not escaped in Name, but handle the
    -- common XML forms in case they occur.
    value = value:gsub("&amp;", "&")
    value = value:gsub("&lt;", "<")
    value = value:gsub("&gt;", ">")
    value = value:gsub("&quot;", '"')
    value = value:gsub("&apos;", "'")

    return value
end

local function getTag(block, tagName)
    return block:match(
        "<" .. tagName .. "[^>]*>(.-)</" .. tagName .. ">"
    )
end

local function numberTag(block, tagName)
    local value = getTag(block, tagName)

    if not value then
        return nil
    end

    return tonumber(value)
end

local function keyedTimeMap(hex)
    if not hex or #hex < 8 then
        return false
    end

    -- Keyed dictionaries begin with big-endian u32 header = 1.
    if hex:sub(1, 8) ~= "00000001" then
        return false
    end

    -- Native retime maps identify themselves as Sm2TimeMap in the keyed
    -- dictionary. UTF-16BE encoded "Sm2TimeMap":
    --   0053006d003200540069006d0065004d00610070
    if hex:lower():find(
        "0053006d003200540069006d0065004d0061007000",
        1,
        true
    ) then
        return true
    end

    -- More permissive fallback for Resolve variants that preserve the
    -- DbType field but differ around its length prefix.
    if hex:lower():find(
        "0053006d003200540069006d0065004d00610070",
        1,
        true
    ) then
        return true
    end

    return false
end

local function makeExactKey(track, startFrame, endFrame, name)
    return table.concat({
        tostring(track),
        tostring(startFrame),
        tostring(endFrame),
        tostring(name)
    }, "|")
end

---------------------------------------------------------------------
-- Header
---------------------------------------------------------------------

print("")
print("================================================")
print("RESOLVE RETIME DETECTOR — DRT")
print("================================================")
print("Timeline       :", timeline:GetName())
print("Timeline Start :", timelineStart)
print("================================================")
print("")

---------------------------------------------------------------------
-- Collect Resolve timeline items FIRST.
-- We use this count to identify the primary SeqContainer inside the DRT.
---------------------------------------------------------------------

local timelineCount = 0
local timelineItems = {}
local itemLookup = {}
local itemsByTrackName = {}

local videoTracks = timeline:GetTrackCount("video")

for track = 1, videoTracks do
    local items = timeline:GetItemListInTrack("video", track) or {}

    timelineItems[track] = {}
    itemsByTrackName[track] = {}

    for index, item in ipairs(items) do
        timelineCount = timelineCount + 1

        local absStart = item:GetStart()
        local absEnd = item:GetEnd()
        local name = item:GetName() or ""

        local record = {
            item = item,
            track = track,
            index = index,
            absStart = absStart,
            absEnd = absEnd,
            relStart = absStart - timelineStart,
            relEnd = absEnd - timelineStart,
            name = name,
            claimed = false
        }

        timelineItems[track][#timelineItems[track] + 1] = record

        itemsByTrackName[track] = itemsByTrackName[track] or {}
        itemsByTrackName[track][name] = itemsByTrackName[track][name] or {}
        itemsByTrackName[track][name][#itemsByTrackName[track][name] + 1] = record

        local exactKey = makeExactKey(
            track,
            record.relStart,
            record.relEnd,
            name
        )

        itemLookup[exactKey] = itemLookup[exactKey] or {}
        itemLookup[exactKey][#itemLookup[exactKey] + 1] = record
    end
end

print("Resolve Video Clips:", timelineCount)
print("Resolve Video Tracks:", videoTracks)
print("")

---------------------------------------------------------------------
-- Export native DRT
---------------------------------------------------------------------

local exportOK, exportResult = pcall(function()
    return timeline:Export(
        drtPath,
        resolve.EXPORT_DRT,
        resolve.EXPORT_NONE
    )
end)

if not exportOK or exportResult ~= true then
    print("ERROR: DRT export failed.")
    print("Result:", tostring(exportResult))
    os.remove(drtPath)
    return
end

---------------------------------------------------------------------
-- Wait for DRT file
---------------------------------------------------------------------

local drtSize = nil

for _ = 1, 40 do
    drtSize = getFileSize(drtPath)

    if drtSize and drtSize > 512 then
        break
    end

    sleepBriefly()
end

if not drtSize or drtSize <= 512 then
    print("ERROR: DRT file was not created correctly.")
    print("Size:", tostring(drtSize))
    os.remove(drtPath)
    return
end

print("DRT Size:", drtSize, "bytes")

---------------------------------------------------------------------
-- Unpack DRT
---------------------------------------------------------------------

local unpackOK = false

if isWindows then
    os.execute("mkdir " .. shellQuote(unpackDir) .. " > NUL 2>&1")

    local command =
        "powershell -NoProfile -ExecutionPolicy Bypass -Command " ..
        shellQuote(
            "Expand-Archive -LiteralPath " ..
            shellQuote(drtPath) ..
            " -DestinationPath " ..
            shellQuote(unpackDir) ..
            " -Force"
        )

    local code = os.execute(command)
    unpackOK = (code == true or code == 0)
else
    os.execute("mkdir -p " .. shellQuote(unpackDir))

    local command =
        "unzip -q -o " ..
        shellQuote(drtPath) ..
        " -d " ..
        shellQuote(unpackDir)

    local code = os.execute(command)
    unpackOK = (code == true or code == 0)
end

if not unpackOK then
    print("ERROR: Could not unpack DRT.")
    print("DRT:", drtPath)
    os.remove(drtPath)
    return
end

---------------------------------------------------------------------
-- Find SeqContainer XML files
---------------------------------------------------------------------

local seqDir = unpackDir .. sep .. "SeqContainer"

local seqFiles = {}

if isWindows then
    local pipe = io.popen(
        "powershell -NoProfile -Command " ..
        shellQuote(
            "Get-ChildItem -LiteralPath " ..
            shellQuote(seqDir) ..
            " -Filter *.xml -File | Select-Object -ExpandProperty FullName"
        )
    )

    if pipe then
        for line in pipe:lines() do
            if line and line ~= "" then
                seqFiles[#seqFiles + 1] = line
            end
        end
        pipe:close()
    end
else
    local pipe = io.popen(
        "find " .. shellQuote(seqDir) .. " -type f -name '*.xml' -print"
    )

    if pipe then
        for line in pipe:lines() do
            if line and line ~= "" then
                seqFiles[#seqFiles + 1] = line
            end
        end
        pipe:close()
    end
end

if #seqFiles == 0 then
    print("ERROR: No SeqContainer XML files found inside DRT.")
    os.remove(drtPath)
    return
end

print("SeqContainers Found:", #seqFiles)

---------------------------------------------------------------------
-- Identify the primary sequence container.
--
-- The current timeline is exported as one principal SeqContainer, while
-- compound/nested content can produce additional containers. We select
-- the container whose video-clip count is closest to Resolve's LIVE
-- video-clip count. On the supplied FF DRT this resolves to the container
-- holding 2823 clips, exactly matching the live timeline.
---------------------------------------------------------------------

local sequenceCandidates = {}

for _, path in ipairs(seqFiles) do
    local text = readFile(path)

    if text then
        local clipCount = 0

        for _ in text:gmatch("<Sm2TiVideoClip\\b") do
            clipCount = clipCount + 1
        end

        sequenceCandidates[#sequenceCandidates + 1] = {
            path = path,
            text = text,
            clipCount = clipCount
        }
    end
end

if #sequenceCandidates == 0 then
    print("ERROR: Could not read SeqContainer XML.")
    os.remove(drtPath)
    return
end

local primary = nil
local primaryDistance = math.huge
local primaryClipCount = -1

for _, candidate in ipairs(sequenceCandidates) do
    local distance = math.abs(candidate.clipCount - timelineCount)

    if distance < primaryDistance
    or (distance == primaryDistance and candidate.clipCount > primaryClipCount) then
        primary = candidate
        primaryDistance = distance
        primaryClipCount = candidate.clipCount
    end
end

if not primary then
    print("ERROR: Could not identify primary DRT sequence container.")
    os.remove(drtPath)
    return
end

print("Primary SeqContainer:", primary.path)
print("Primary Clip Count  :", primary.clipCount)
print("Count Difference    :", primaryDistance)
print("")

---------------------------------------------------------------------
-- Parse DRT retime clips
---------------------------------------------------------------------

local drtRetimeEvents = {}
local drtVideoTrack = 0

for trackBlock in primary.text:gmatch("<Sm2TiTrack[^>]*>(.-)</Sm2TiTrack>") do
    drtVideoTrack = drtVideoTrack + 1

    for clipBlock in trackBlock:gmatch("<Sm2TiVideoClip[^>]*>(.-)</Sm2TiVideoClip>") do
        local name = normalizeName(getTag(clipBlock, "Name"))
        local startFrame = numberTag(clipBlock, "Start")
        local duration = numberTag(clipBlock, "Duration")
        local timeMap = getTag(clipBlock, "MediaTimemapBA")

        if name and name ~= ""
        and startFrame ~= nil
        and duration ~= nil
        and timeMap ~= nil then
            if keyedTimeMap(timeMap) then
                local endFrame = startFrame + duration

                drtRetimeEvents[#drtRetimeEvents + 1] = {
                    track = drtVideoTrack,
                    start = startFrame,
                    finish = endFrame,
                    duration = duration,
                    name = name,
                    timemap = timeMap,
                    drtIndex = #drtRetimeEvents + 1
                }
            end
        end
    end
end

print("DRT Video Tracks   :", drtVideoTrack)
print("DRT Native Retimes :", #drtRetimeEvents)
print("")

---------------------------------------------------------------------
-- Match DRT retimes directly to Resolve timeline items.
--
-- Exact match:
--   live track
--   + relative start
--   + relative end
--   + clip name
--
-- If that exact key has exactly one item, it is a deterministic match.
-- No XML fallback or fuzzy matching is used.
---------------------------------------------------------------------

local matchedCount = 0
local unmatchedCount = 0
local duplicateKeyCount = 0

local matchResults = {}

for _, event in ipairs(drtRetimeEvents) do
    local key = makeExactKey(
        event.track,
        event.start,
        event.finish,
        event.name
    )

    local candidates = itemLookup[key]

    if candidates and #candidates == 1 and not candidates[1].claimed then
        local candidate = candidates[1]
        candidate.claimed = true
        matchedCount = matchedCount + 1

        matchResults[#matchResults + 1] = {
            event = event,
            candidate = candidate,
            method = "exact"
        }
    else
        if candidates and #candidates > 1 then
            duplicateKeyCount = duplicateKeyCount + 1
        end

        unmatchedCount = unmatchedCount + 1

        matchResults[#matchResults + 1] = {
            event = event,
            candidate = nil,
            method = "unmatched"
        }
    end
end

---------------------------------------------------------------------
-- Apply Brown color to matched retimed clips
---------------------------------------------------------------------

local colorSuccessCount = 0

for _, result in ipairs(matchResults) do
    local event = result.event
    local itemRecord = result.candidate

    if itemRecord then
        local colorOK, colorResult = safeCall(function()
            return itemRecord.item:SetClipColor(CLIP_COLOR)
        end)

        if colorOK and colorResult == true then
            colorSuccessCount = colorSuccessCount + 1
        end

        print(
            "RETIME:",
            event.name,
            "| Track:", event.track,
            "| Timeline:", itemRecord.absStart, "->", itemRecord.absEnd,
            "| DRT:", event.start, "->", event.finish,
            "| Color OK:", tostring(colorOK),
            "| Color Result:", tostring(colorResult)
        )
    end
end

---------------------------------------------------------------------
-- Cocoa markers for genuine unmatched DRT retimes
--
-- These should normally be ZERO. A marker is added only when an exact
-- DRT->Resolve mapping fails, so a real integration problem remains visible.
---------------------------------------------------------------------

local markerSuccessCount = 0

local function markerCustomData(event)
    return table.concat({
        "ResolveRetimeDetectorDRT",
        tostring(event.track),
        tostring(event.start),
        tostring(event.finish),
        tostring(event.name)
    }, "|")
end

for _, result in ipairs(matchResults) do
    if result.method == "unmatched" then
        local event = result.event
        local customData = markerCustomData(event)

        local markerExists = false

        local existsOK, existingMarker = safeCall(function()
            return timeline:GetMarkerByCustomData(customData)
        end)

        if existsOK and existingMarker then
            markerExists = true
        end

        local markerFrame = timelineStart + event.start

        -- If the DRT event has an unusable start (should not happen for DRT),
        -- place the marker at timeline start rather than crashing.
        if markerFrame < timelineStart then
            markerFrame = timelineStart
        end

        local duration = event.duration

        if duration < 1 then
            duration = 1
        end

        if not markerExists then
            local markerOK, markerResult = safeCall(function()
                return timeline:AddMarker(
                    markerFrame,
                    MARKER_COLOR,
                    MARKER_PREFIX .. event.name,
                    "DRT retime could not be matched exactly. " ..
                    "Track=" .. tostring(event.track) ..
                    ", Start=" .. tostring(event.start) ..
                    ", End=" .. tostring(event.finish),
                    duration,
                    customData
                )
            end)

            if markerOK and markerResult == true then
                markerSuccessCount = markerSuccessCount + 1
            end

            print("")
            print("UNMATCHED DRT RETIME:", event.name)
            print("Track:", event.track)
            print("DRT:", event.start, "->", event.finish)
            print("Cocoa Marker OK:", tostring(markerOK))
            print("Cocoa Marker Result:", tostring(markerResult))
        else
            print("")
            print("UNMATCHED DRT RETIME:", event.name)
            print("Cocoa Marker: already exists")
        end
    end
end

---------------------------------------------------------------------
-- Cleanup temporary export
---------------------------------------------------------------------

os.remove(drtPath)

-- Do not recursively delete the unpack directory using Lua code. Use
-- platform-native commands so no external Lua package is required.
if isWindows then
    os.execute(
        "powershell -NoProfile -Command " ..
        shellQuote("Remove-Item -LiteralPath " .. shellQuote(unpackDir) .. " -Recurse -Force -ErrorAction SilentlyContinue")
    )
else
    os.execute("rm -rf " .. shellQuote(unpackDir))
end

---------------------------------------------------------------------
-- Summary
---------------------------------------------------------------------

print("")
print("================================================")
print("RETIME SCAN COMPLETE")
print("================================================")
print("Timeline Clips       :", timelineCount)
print("DRT Video Tracks     :", drtVideoTrack)
print("DRT Retimes          :", #drtRetimeEvents)
print("Matched              :", matchedCount)
print("Genuine Unmatched    :", unmatchedCount)
print("Duplicate Key Issues :", duplicateKeyCount)
print("Brown Colors OK      :", colorSuccessCount)
print("Cocoa Markers OK     :", markerSuccessCount)
print("Clip Color           :", CLIP_COLOR)
print("Marker Color         :", MARKER_COLOR)
print("================================================")
print("Finished.")
