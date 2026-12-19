' Place a shortcut to this file in shell:startup to auto-start WinPad Remote silently.
' Update the folder path below if you saved winpad_server somewhere else.
Dim shell
Set shell = CreateObject("WScript.Shell")
shell.CurrentDirectory = "C:\winpad_server"
shell.Run """C:\winpad_server\.venv\Scripts\pythonw.exe"" server.py --quiet", 0, False
