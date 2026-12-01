Starhop video sky: rendering it on this PC
==========================================

What this does: renders the background of Starhop's 25-second video (the "sky", 747 frames) in Blender on this
PC's graphics card. It should take about 4 to 6 hours. Nick's Mac adds the app's pieces on top afterwards.

You need: Blender 5.3 from Steam (already installed), a recent NVIDIA driver, and about 6 GB free on the drive.

1. Right-click the zip, choose Properties, tick "Unblock" at the bottom, and press OK. (That stops Windows from
   blocking the files.) Then extract the zip, for example to the Desktop.
2. In the extracted folder, double-click "Render Starhop sky.bat".
3. Leave the window open. It shows each frame as it finishes and the time left. The PC won't go to sleep while it
   works; the screen may turn off, and that's fine. Light use of the PC is OK, but games or anything else heavy on
   the graphics card will slow it down.
4. When it says DONE, it opens the folder holding starhop-sky-frames.zip (about 1.6 GB). Upload that file to
   Google Drive, OneDrive or whatever is easiest, and send Nick the link.

If it stops (a crash, a restart, the window closed): double-click the .bat again. It picks up where it left off.
If it says it can't see the graphics card: update the NVIDIA driver, restart the PC, and run it again.
If anything else goes wrong: send Nick render-log.txt from the same folder.
