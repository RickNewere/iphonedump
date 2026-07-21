' Launches the IphoneDump Windows app with a double-click, no console window.
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
appDir = fso.GetParentFolderName(WScript.ScriptFullName)
sh.CurrentDirectory = appDir
electron = appDir & "\node_modules\electron\dist\electron.exe"
sh.Run """" & electron & """ """ & appDir & """", 0, False
