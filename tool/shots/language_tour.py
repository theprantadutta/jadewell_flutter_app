"""Saves a screenshot for every `[SHOT] <language>/<screen>` the language tour prints.

  flutter build apk --profile --dart-define=JW_DEMO=true --dart-define=JW_LANGUAGE_TOUR=true
  python tool/shots/language_tour.py <adb-serial> <folder>

Launches the installed app, writes <folder>/<language>/<screen>.png, reports layout
errors from the log, and leaves the app closed with the device on its home screen.
"""
import pathlib
import subprocess
import sys

serial, folder = sys.argv[1], pathlib.Path(sys.argv[2])
PKG = "com.pranta.jadewell"


def adb(*args, **kw):
    return subprocess.run(["adb", "-s", serial, *args], capture_output=True, **kw)


adb("shell", "am", "force-stop", PKG)
adb("logcat", "-c")
log = subprocess.Popen(["adb", "-s", serial, "logcat", "-v", "raw", "-s", "flutter:V"], stdout=subprocess.PIPE)
shots, last, problems = 0, "start", []
try:
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    for raw in log.stdout:
        line = raw.decode("utf-8", "replace").strip()
        if "overflowed" in line or "Exception" in line or "No Material" in line:
            problems.append(f"after {last}: {line}")
        if not line.startswith("[SHOT] "):
            continue
        last = line[7:]
        if last == "done":
            break
        png = adb("exec-out", "screencap", "-p").stdout
        path = folder / f"{last}.png"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(png)
        shots += 1
finally:
    log.kill()
    adb("shell", "am", "force-stop", PKG)
    adb("shell", "input", "keyevent", "3")
print(f"{serial}: {shots} screenshots, last {last}, {len(problems)} problems")
print("\n".join(problems))
