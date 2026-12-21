-- Source TC 00:00:00:00 - Lua

pm = resolve:GetProjectManager()
proj = pm:GetCurrentProject()
mp = proj:GetMediaPool()

folder = mp:GetCurrentFolder()
clips = folder:GetClipList()

local clipCount = 0

for k, clip in pairs(clips) do
    if type(k) == "number" then
        clipCount = clipCount + 1
    end
end

print("For " .. clipCount .. " clips in " .. folder:GetName())

local successCount = 0
local failCount = 0

for k, clip in pairs(clips) do

    if type(k) ~= "number" then
        goto continue
    end

    local filename = clip:GetClipProperty("File Name") or clip:GetName()

    local ok = clip:SetClipProperty(
        "Start TC",
        "00:00:00:00"
    )

    if ok then
        print("*success*  " .. filename)
        successCount = successCount + 1
    else
        print("!failed!!  " .. filename)
        failCount = failCount + 1
    end

    ::continue::
end

print("")
print("================================")
print("Successful : " .. successCount)
print("Failed     : " .. failCount)
print("================================")
