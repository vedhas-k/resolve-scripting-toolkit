-- Stills LUA v4 (Renders all timelines)

----------------------------------------------------------------------
-- Export one TIFF at every timeline marker
-- Processes ALL timelines in the current project
-- Works with arbitrary timeline start timecodes
-- Uses Render Preset: STILLS
-- Automatically starts rendering ONLY the jobs created by this script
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

----------------------------------------------------------
-- SETTINGS
----------------------------------------------------------

local RENDER_PRESET = "STILLS"

----------------------------------------------------------
-- Save current timeline
----------------------------------------------------------

local originalTimeline = project:GetCurrentTimeline()

----------------------------------------------------------
-- Load render preset once
----------------------------------------------------------

if not project:LoadRenderPreset(RENDER_PRESET) then
    print("Could not load render preset: " .. RENDER_PRESET)
    return
end

----------------------------------------------------------
-- Counters
----------------------------------------------------------

local createdJobs = {}

local timelineCount = project:GetTimelineCount()
local processedTimelines = 0
local skippedTimelines = 0
local totalMarkers = 0

----------------------------------------------------------
-- Helper functions
----------------------------------------------------------

local function tcToFrames(tc, fps)

    local h,m,s,f = tc:match("(%d+):(%d+):(%d+):(%d+)")

    h = tonumber(h)
    m = tonumber(m)
    s = tonumber(s)
    f = tonumber(f)

    return (((h * 60 + m) * 60 + s) * fps) + f
end

local function framesToTC(frames, fps)

    local total = math.floor(frames)

    local h = math.floor(total / (3600 * fps))
    total = total % (3600 * fps)

    local m = math.floor(total / (60 * fps))
    total = total % (60 * fps)

    local s = math.floor(total / fps)
    local f = total % fps

    return string.format("%02d:%02d:%02d:%02d", h, m, s, f)
end

----------------------------------------------------------
-- Process every timeline
----------------------------------------------------------

for i = 1, timelineCount do

    local timeline = project:GetTimelineByIndex(i)

    if timeline then

        project:SetCurrentTimeline(timeline)

        local timelineName = timeline:GetName() or ("Timeline " .. i)

        print("")
        print("===================================================")
        print(string.format("Timeline %d/%d", i, timelineCount))
        print(timelineName)
        print("===================================================")

        local fps =
            tonumber(timeline:GetSetting("timelineFrameRate")) or
            tonumber(project:GetSetting("timelineFrameRate")) or
            24

        local startTC = timeline:GetStartTimecode()
        local startFrame = tcToFrames(startTC, fps)

        local markers = timeline:GetMarkers()

        if not markers or next(markers) == nil then

            skippedTimelines = skippedTimelines + 1
            print("No markers. Skipping.")

        else

            processedTimelines = processedTimelines + 1

            local frames = {}

            for frame,_ in pairs(markers) do
                table.insert(frames, frame)
            end

            table.sort(frames)

            print("Start TC    : " .. startTC)
            print("Marker Count: " .. #frames)

            totalMarkers = totalMarkers + #frames

            for _, markerFrame in ipairs(frames) do

                local marker = markers[markerFrame]

                local absoluteFrame = startFrame + markerFrame

                print("-------------------------------------")
                print("Marker   : " .. (marker.name or ""))
                print("Relative : " .. markerFrame)
                print("Absolute : " .. absoluteFrame)
                print("TC       : " .. framesToTC(absoluteFrame, fps))

                project:SetRenderSettings({
                    MarkIn = absoluteFrame,
                    MarkOut = absoluteFrame
                })

                local jobID = project:AddRenderJob()

                if jobID then
                    table.insert(createdJobs, jobID)
                    print("Render job added.")
                else
                    print("FAILED to add render job.")
                end

            end
        end
    end
end

----------------------------------------------------------
-- Restore original timeline
----------------------------------------------------------

if originalTimeline then
    project:SetCurrentTimeline(originalTimeline)
end

----------------------------------------------------------
-- Summary
----------------------------------------------------------

print("")
print("===================================================")
print("SUMMARY")
print("===================================================")
print("Total Timelines    : " .. timelineCount)
print("Processed          : " .. processedTimelines)
print("Skipped (No Marker): " .. skippedTimelines)
print("Markers Found      : " .. totalMarkers)
print("Render Jobs        : " .. #createdJobs)

----------------------------------------------------------
-- Start rendering
----------------------------------------------------------

if #createdJobs > 0 then

    print("")
    print("Starting render...")

    local ok, result = pcall(function()
        return project:StartRendering(createdJobs)
    end)

    if not ok or result ~= true then

        print("UUID render start failed.")
        print("Trying StartRendering()...")

        local ok2, result2 = pcall(function()
            return project:StartRendering()
        end)

        print("Fallback Result:", ok2, result2)
    end

else

    print("No render jobs created.")

end

print("")
print("Finished.")
