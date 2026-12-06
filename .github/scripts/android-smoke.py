import json
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

OUTPUT = Path("android-check")
OUTPUT.mkdir(exist_ok=True)


def adb(*args, binary=False, check=True):
    return subprocess.run(
        ["adb", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        check=check, text=not binary, timeout=40,
    ).stdout


def screenshot(name):
    (OUTPUT / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p", binary=True))


def find(label, timeout=30):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        adb("shell", "uiautomator", "dump", "/sdcard/qcut-window.xml", check=False)
        xml = adb("exec-out", "cat", "/sdcard/qcut-window.xml", check=False)
        (OUTPUT / "last-window.xml").write_text(xml)
        try:
            root = ET.fromstring(xml)
        except ET.ParseError:
            continue
        node = next((node for node in root.iter("node") if label in (
            node.get("text"), node.get("content-desc")
        )), None)
        if node is not None:
            return node
    raise AssertionError(f"Android UI did not display {label!r}")


def tap(label, timeout=30):
    node = find(label, timeout)
    left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


try:
    fixture = OUTPUT / "qcut-test.mp4"
    subprocess.run([
        "ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc2=s=320x240:r=30",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "2",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", str(fixture),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    adb("push", str(fixture), "/sdcard/Download/qcut-test.mp4")
    adb("install", "app/build/outputs/apk/debug/app-debug.apk")
    adb("shell", "am", "start", "-W", "-n", "com.qcut.editor/.MainActivity")
    find("Мои проекты")
    screenshot("home")
    tap("Создать проект")
    tap("Создать")
    find("Проект 1")
    tap("Добавить клип")
    # Open DocumentsUI's Downloads root to see the file without waiting for media indexing.
    tap("Show roots")
    tap("Downloads")
    tap(fixture.name)
    find(fixture.name)
    screenshot("editor")
    tap("Экспорт")
    tap("720p")
    screenshot("export")
    tap("Сохранить видео")
    find("Видео сохранено", timeout=100)
    screenshot("saved")
    adb("pull", "/sdcard/Movies/QCut/Проект 1.mp4", str(OUTPUT / "exported.mp4"))
    probe = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
        "stream=codec_name,width,height:stream_side_data=rotation",
        "-of", "json", str(OUTPUT / "exported.mp4"),
    ], text=True))["streams"][0]
    width, height = probe["width"], probe["height"]
    if any(abs(data.get("rotation", 0)) % 180 == 90 for data in probe.get("side_data_list", [])):
        width, height = height, width
    assert (probe["codec_name"], width, height) == ("h264", 720, 1280), probe
finally:
    screenshot("last-screen")
    (OUTPUT / "logcat.txt").write_text(adb("logcat", "-d", "-t", "2500", check=False))
