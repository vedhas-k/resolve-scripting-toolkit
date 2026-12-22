-- Patch LUA v2 (Renders all timelines)

----------------------------------------------------------------------
-- Render Full Clips At Timeline Markers
-- Processes ALL timelines in the current project
--
-- Uses Render Preset: PATCH
-- Renders entire clip containing each marker
-- Searches lowest video track first (V1 upward)
-- Skips duplicate clips
-- Automatically renders only jobs created by script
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

local RENDER_PRESET = "PATCH"

----------------------------------------------------------
-- SAVE CURRENT TIMELINE
----------------------------------------------------------

local originalTimeline =
    project:GetCurrentTimeline()

----------------------------------------------------------
-- LOAD PRESET
----------------------------------------------------------

if not project:LoadRenderPreset(RENDER_PRESET) then
    print("Could not load preset: " .. RENDER_PRESET)
    return
end

----------------------------------------------------------
-- STORAGE
----------------------------------------------------------

local createdJobs = {}

local timelineCount =
    project:GetTimelineCount()

local processedTimelines = 0
local skippedTimelines = 0
local totalMarkers = 0
local totalClips = 0

----------------------------------------------------------
-- PROCESS TIMELINES
----------------------------------------------------------

for i = 1, timelineCount do

    local timeline =
        project:GetTimelineByIndex(i)

    if timeline then

        project:SetCurrentTimeline(timeline)

        local timelineName =
            timeline:GetName() or
            ("Timeline " .. i)

        print("")
        print("===================================================")
        print(string.format(
            "Timeline %d/%d",
            i,
            timelineCount
        ))
        print(timelineName)
        print("===================================================")

        local markers =
            timeline:GetMarkers()

        if not markers or next(markers) == nil then

            skippedTimelines =
                skippedTimelines + 1

            print("No markers. Skipping.")

        else

            processedTimelines =
                processedTimelines + 1

            local timelineStartFrame =
                timeline:GetStartFrame()

            local markerFrames = {}

            for frame,_ in pairs(markers) do
                table.insert(markerFrames, frame)
            end

            table.sort(markerFrames)

            totalMarkers =
                totalMarkers + #markerFrames

            print(
                "Start Frame :",
                timelineStartFrame
            )

            print(
                "Marker Count:",
                #markerFrames
            )

            --------------------------------------------------
            -- DUPLICATE CLIP PROTECTION
            --------------------------------------------------

            local processedClips = {}

            --------------------------------------------------
            -- FIND CLIP CONTAINING FRAME
            --------------------------------------------------

            local function findClipAtFrame(absFrame)

                local trackCount =
                    timeline:GetTrackCount("video")

                -- V1 upward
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

            --------------------------------------------------
            -- PROCESS MARKERS
            --------------------------------------------------

            for _,markerFrame in ipairs(markerFrames) do

                local marker =
                    markers[markerFrame]

                local absoluteMarkerFrame =
                    timelineStartFrame +
                    markerFrame

                print("-------------------------------------")
                print(
                    "Marker:",
                    marker.name or ""
                )

                print(
                    "Relative:",
                    markerFrame
                )

                print(
                    "Absolute:",
                    absoluteMarkerFrame
                )

                local item, track =
                    findClipAtFrame(
                        absoluteMarkerFrame
                    )

                if not item then

                    print(
                        "No clip found."
                    )

                else

                    local clipID =
                        item:GetUniqueId()

                    if processedClips[clipID] then

                        print(
                            "Already processed:"
                        )

                        print(
                            item:GetName()
                        )

                    else

                        processedClips[clipID] = true

                        local clipStart =
                            item:GetStart()

                        local clipEnd =
                            item:GetEnd() - 1

                        print(
                            "Track:",
                            track
                        )

                        print(
                            "Clip:",
                            item:GetName()
                        )

                        print(
                            "Start:",
                            clipStart
                        )

                        print(
                            "End:",
                            clipEnd
                        )

                        --------------------------------------------------
                        -- SET RENDER RANGE
                        --------------------------------------------------

                        project:SetRenderSettings({

                            MarkIn = clipStart,
                            MarkOut = clipEnd

                        })

                        --------------------------------------------------
                        -- ADD JOB
                        --------------------------------------------------

                        local jobID =
                            project:AddRenderJob()

                        if jobID then

                            table.insert(
                                createdJobs,
                                jobID
                            )

                            totalClips =
                                totalClips + 1

                            print(
                                "Render job added."
                            )

                        else

                            print(
                                "FAILED TO ADD JOB"
                            )

                        end
                    end
                end
            end
        end
    end
end

----------------------------------------------------------
-- RESTORE ORIGINAL TIMELINE
----------------------------------------------------------

if originalTimeline then
    project:SetCurrentTimeline(
        originalTimeline
    )
end

----------------------------------------------------------
-- SUMMARY
----------------------------------------------------------

print("")
print("===================================================")
print("SUMMARY")
print("===================================================")

print(
    "Total Timelines    : "
    .. timelineCount
)

print(
    "Processed          : "
    .. processedTimelines
)

print(
    "Skipped (No Marker): "
    .. skippedTimelines
)

print(
    "Markers Found      : "
    .. totalMarkers
)

print(
    "Clips Found        : "
    .. totalClips
)

print(
    "Render Jobs        : "
    .. #createdJobs
)

----------------------------------------------------------
-- START RENDER
----------------------------------------------------------

if #createdJobs > 0 then

    print("")
    print(
        "Starting render..."
    )

    local ok, result =
        pcall(function()
            return project:StartRendering(
                createdJobs
            )
        end)

    if not ok or result ~= true then

        print(
            "Job list render start failed."
        )

        print(
            "Retrying with the same job IDs as separate arguments..."
        )

        local ok2, result2 =
            pcall(function()
                return project:StartRendering(unpack(createdJobs))
            end)

        print(
            "Fallback Result:",
            ok2,
            result2
        )

        -- Never call StartRendering() without job IDs: that would render
        -- every job in the queue, including ones this script did not add.
        if not ok2 or result2 ~= true then
            print("Render not started. Start the new jobs from the render queue.")
        end
    end

else

    print(
        "No render jobs created."
    )

end

print("")
print("Finished.")
