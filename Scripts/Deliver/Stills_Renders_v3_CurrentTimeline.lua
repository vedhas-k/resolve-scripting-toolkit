-- Stills LUA v3 (Renders Current Timeline)

----------------------------------------------------------------------
-- Export one TIFF at every timeline marker
-- Works with arbitrary timeline start timecodes
-- Uses Render Preset: STILLS
-- Automatically starts rendering the jobs created by this script
----------------------------------------------------------------------

resolve = Resolve()

if not resolve then
    print("Resolve API unavailable.")
    return
end

pm = resolve:GetProjectManager()
project = pm:GetCurrentProject()

if not project then
    print("No project open.")
    return
end

timeline = project:GetCurrentTimeline()

if not timeline then
    print("No timeline.")
    return
end

----------------------------------------------------------
-- SETTINGS
----------------------------------------------------------

local RENDER_PRESET = "STILLS"

----------------------------------------------------------
-- FPS
----------------------------------------------------------

-- Whole-number timecode base (23.976 -> 24, "29.97 DF" -> 30).
-- Only used to print a non-drop timecode; render ranges use frame numbers.
local function timecodeBase(value)
    local rate = tonumber(tostring(value or ""):match("[%d%.]+"))
    return rate and math.floor(rate + 0.5)
end

local fps =
    timecodeBase(timeline:GetSetting("timelineFrameRate")) or
    timecodeBase(project:GetSetting("timelineFrameRate")) or
    24

----------------------------------------------------------
-- Timecode helpers
----------------------------------------------------------

local function framesToTC(fr)

    local total = math.floor(fr)

    local h = math.floor(total/(3600*fps))
    total = total%(3600*fps)

    local m = math.floor(total/(60*fps))
    total = total%(60*fps)

    local s = math.floor(total/fps)
    local f = total%fps

    return string.format(
        "%02d:%02d:%02d:%02d",
        h,m,s,f
    )

end

----------------------------------------------------------
-- Timeline start
----------------------------------------------------------

local startTC = timeline:GetStartTimecode()

local startFrame = timeline:GetStartFrame()

print("-----------------------------------------")
print("Timeline Start TC    :",startTC)
print("Timeline Start Frame :",startFrame)
print("-----------------------------------------")

----------------------------------------------------------
-- Markers
----------------------------------------------------------

local markers = timeline:GetMarkers()

if not markers or next(markers)==nil then
    print("No markers.")
    return
end

----------------------------------------------------------
-- Load preset once
----------------------------------------------------------

if not project:LoadRenderPreset(RENDER_PRESET) then
    print("Could not load preset:",RENDER_PRESET)
    return
end

----------------------------------------------------------
-- Sort markers
----------------------------------------------------------

local frames={}

for f,_ in pairs(markers) do
    table.insert(frames,f)
end

table.sort(frames)

----------------------------------------------------------
-- Store created job IDs
----------------------------------------------------------

local createdJobs = {}

----------------------------------------------------------
-- Build render jobs
----------------------------------------------------------

for _,markerFrame in ipairs(frames) do

    local marker = markers[markerFrame]

    local absoluteFrame =
        startFrame + markerFrame

    print("-----------------------------------------")
    print("Marker   :",marker.name or "")
    print("Relative :",markerFrame)
    print("Absolute :",absoluteFrame)
    print("TC (NDF) :",framesToTC(absoluteFrame))

    project:SetRenderSettings({

        MarkIn = absoluteFrame,
        MarkOut = absoluteFrame

    })

    local jobID = project:AddRenderJob()

    if jobID then
        table.insert(createdJobs, jobID)
        print("Render job added.")
        print("Job ID:", jobID)
    else
        print("FAILED.")
    end

end

----------------------------------------------------------
-- Summary
----------------------------------------------------------

print("-----------------------------------------")
print("Created "..#createdJobs.." render jobs.")

----------------------------------------------------------
-- Start rendering
----------------------------------------------------------

if #createdJobs > 0 then

    print("-----------------------------------------")
    print("Starting render using job UUID list...")

    local ok, result = pcall(function()
        return project:StartRendering(createdJobs)
    end)

    print("pcall:", ok)
    print("Return:", result)

    ------------------------------------------------------
    -- Fallback
    ------------------------------------------------------

    if not ok or result ~= true then

        print("-----------------------------------------")
        print("Job list render start failed.")
        print("Retrying with the same job IDs as separate arguments...")

        local ok2, result2 = pcall(function()
            return project:StartRendering(unpack(createdJobs))
        end)

        print("pcall:", ok2)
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
