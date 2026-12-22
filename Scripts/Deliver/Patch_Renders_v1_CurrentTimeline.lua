-- Patch LUA v1 (Renders Current Timeline)

----------------------------------------------------------------------
-- Render Full Clips At Timeline Markers
--
-- Uses Render Preset: PATCH
-- Marker frames are timeline-relative
-- Clip positions are absolute timeline frames
--
-- Finds clip containing each marker
-- Renders entire clip duration
-- Skips duplicate clips
-- Renders only jobs created by this script
----------------------------------------------------------------------

resolve = Resolve()

if not resolve then
    print("Resolve API unavailable.")
    return
end

local pm = resolve:GetProjectManager()
local project = pm:GetCurrentProject()

if not project then
    print("No project open.")
    return
end

local timeline = project:GetCurrentTimeline()

if not timeline then
    print("No timeline.")
    return
end

----------------------------------------------------------
-- SETTINGS
----------------------------------------------------------

local RENDER_PRESET = "PATCH"

----------------------------------------------------------
-- LOAD PRESET
----------------------------------------------------------

if not project:LoadRenderPreset(RENDER_PRESET) then
    print("Could not load preset:", RENDER_PRESET)
    return
end

----------------------------------------------------------
-- TIMELINE START
----------------------------------------------------------

local timelineStartFrame =
    timeline:GetStartFrame()

print("-----------------------------------------")
print("Timeline :", timeline:GetName())
print("Start Frame :", timelineStartFrame)
print("-----------------------------------------")

----------------------------------------------------------
-- MARKERS
----------------------------------------------------------

local markers = timeline:GetMarkers()

if not markers or next(markers) == nil then
    print("No markers found.")
    return
end

----------------------------------------------------------
-- SORT MARKERS
----------------------------------------------------------

local markerFrames = {}

for frame,_ in pairs(markers) do
    table.insert(markerFrames, frame)
end

table.sort(markerFrames)

----------------------------------------------------------
-- STORAGE
----------------------------------------------------------

local createdJobs = {}
local processedClips = {}

----------------------------------------------------------
-- FIND LOWEST VIDEO CLIP CONTAINING FRAME
----------------------------------------------------------

local function findClipAtFrame(absFrame)

    local trackCount =
        timeline:GetTrackCount("video")

    -- Search V1 upward
    for track = 1, trackCount do

        local items =
            timeline:GetItemListInTrack(
                "video",
                track
            )

        if items then

            for _,item in ipairs(items) do

                local clipStart =
                    item:GetStart()

                local clipEnd =
                    item:GetEnd()

                if absFrame >= clipStart and
                   absFrame < clipEnd then

                    return item, track

                end
            end
        end
    end

    return nil, nil
end

----------------------------------------------------------
-- CREATE JOBS
----------------------------------------------------------

for _,markerFrame in ipairs(markerFrames) do

    local marker =
        markers[markerFrame]

    local absoluteMarkerFrame =
        timelineStartFrame + markerFrame

    print("-----------------------------------------")
    print("Marker Name     :", marker.name or "")
    print("Marker Relative :", markerFrame)
    print("Marker Absolute :", absoluteMarkerFrame)

    local item, track =
        findClipAtFrame(absoluteMarkerFrame)

    if not item then

        print("No clip found.")
        goto continue

    end

    local clipID =
        item:GetUniqueId()

    if processedClips[clipID] then

        print("Already processed:")
        print(item:GetName())

        goto continue

    end

    processedClips[clipID] = true

    local clipStart =
        item:GetStart()

    local clipEnd =
        item:GetEnd() - 1

    print("Track      :", track)
    print("Clip       :", item:GetName())
    print("Clip Start :", clipStart)
    print("Clip End   :", clipEnd)

    ------------------------------------------------------
    -- SET IN/OUT TO ENTIRE CLIP
    ------------------------------------------------------

    project:SetRenderSettings({

        MarkIn  = clipStart,
        MarkOut = clipEnd

    })

    ------------------------------------------------------
    -- ADD JOB
    ------------------------------------------------------

    local jobID =
        project:AddRenderJob()

    if jobID then

        table.insert(
            createdJobs,
            jobID
        )

        print("Render job added.")
        print("Job ID:", jobID)

    else

        print("FAILED TO ADD JOB")

    end

    ::continue::
end

----------------------------------------------------------
-- SUMMARY
----------------------------------------------------------

print("-----------------------------------------")
print("Created " .. #createdJobs .. " render jobs.")
print("-----------------------------------------")

----------------------------------------------------------
-- START RENDERING
----------------------------------------------------------

if #createdJobs > 0 then

    print("Starting render using job UUID list...")

    local ok, result = pcall(function()
        return project:StartRendering(createdJobs)
    end)

    print("pcall :", ok)
    print("Return:", result)

    ------------------------------------------------------
    -- FALLBACK
    ------------------------------------------------------

    if not ok or result ~= true then

        print("-----------------------------------------")
        print("Job list render start failed.")
        print("Retrying with the same job IDs as separate arguments...")

        local ok2, result2 = pcall(function()
            return project:StartRendering(unpack(createdJobs))
        end)

        print("pcall :", ok2)
        print("Return:", result2)

        -- Never call StartRendering() without job IDs: that would render
        -- every job in the queue, including ones this script did not add.
        if not ok2 or result2 ~= true then
            print("Render not started. Start the new jobs from the render queue.")
        end

    end

else

    print("No render jobs created.")

end

print("-----------------------------------------")
print("Finished.")
