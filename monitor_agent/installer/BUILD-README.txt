BUILD THE WINDOWS INSTALLER

Extract this update into the Schedulr-Redesigned project root.
It adds only monitor_agent/installer files.

Prerequisites: existing successful agent build, Inno Setup compiler.
Close the portable agent before installing or testing its installed copy.

From the project root in PowerShell:
  .\monitor_agent\.venv\Scripts\python.exe .\monitor_agent\installer\prepare_installer.py

Open monitor_agent\installer\SchedulrAgent.iss in Inno Setup Compiler.
Choose Build > Compile. Output:
  monitor_agent\release\SchedulrAgent-Setup.exe

Run the installer normally (no elevation required). Verify the Start Menu
shortcut, optional desktop shortcut, pairing and live uploads, stop/reopen,
and uninstall. For a true fresh-user test, use a separate Windows user or
another authorized PC and a separate Schedulr account.

The startup checkbox opens the GUI at sign-in, not unattended monitoring.
The installer is unsigned unless you separately sign it. Do not disable
Windows security or bypass organizational restrictions to run it.
Do not commit dist/, release/, credentials or local configuration to Git.

This installer packages the tested EXE; it does not rebuild the Python
agent or modify Flutter, Supabase, or existing credentials.
