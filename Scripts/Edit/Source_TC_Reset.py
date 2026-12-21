# Source TC 00:00:00:00 - Python 3

pm = resolve.GetProjectManager()
proj = pm.GetCurrentProject()
mp = proj.GetMediaPool()
bin = mp.GetCurrentFolder()
clips = bin.GetClipList()

print('For ' + str(len(clips)) + ' clips in ' + bin.GetName())

for c in clips:
   result = ''
   
   if c.SetClipProperty('Start TC', '00:00:00:00'):
      result = '*success*'
   else:
      result = '!failed!!'
