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
        node = next((node for node in root.iter("node") if any(
            (label.fullmatch(value) if isinstance(label, re.Pattern) else label == value)
            for value in (node.get("text", ""), node.get("content-desc", ""))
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
    speech = OUTPUT / "speech.wav"
    model = OUTPUT / "vosk-model-small-en-us-0.15.zip"
    subprocess.run([
        "espeak-ng", "-v", "en-us", "-s", "138", "-w", str(speech),
        "Hello everyone. This is a video. We can make subtitles.",
    ], check=True)
    subprocess.run([
        "curl", "--fail", "--location", "--retry", "2", "--max-time", "120",
        "--output", str(model), "https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip",
    ], check=True)
    subprocess.run([
        "ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc2=s=320x576:r=30",
        "-i", str(speech), "-af", "adelay=1000,apad=pad_dur=1.1", "-shortest",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", str(fixture),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    adb("push", str(fixture), "/sdcard/Download/qcut-test.mp4")
    adb("push", str(model), f"/sdcard/Download/{model.name}")
    model.unlink()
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
    tap("Речь")
    tap("Анализировать клип")
    find("Пауза", timeout=70)
    tap("Удалить выбранное")
    tap(fixture.name)
    tap("Речь")
    tap("Автосубтитры")
    tap("Английский")
    tap("Установить ZIP")
    try:
        tap(model.name, timeout=6)
    except AssertionError:
        tap("Show roots")
        tap("Downloads")
        tap(model.name)
    find("Модель установлена.", timeout=100)
    tap("Анализировать клип")
    tap(re.compile(r"Добавить субтитры \([1-9]\d*\)"), timeout=120)
    tap("Плавно")
    screenshot("subtitles")
    adb("shell", "input", "keyevent", "4")
    tap("1080p")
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
    for file in (fixture, OUTPUT / "exported.mp4"):
        seconds = float(subprocess.check_output([
            "ffprobe", "-v", "error", "-show_entries", "format=duration",
            "-of", "csv=p=0", str(file),
        ], text=True).strip())
        if file == fixture:
            input_seconds = seconds
        else:
            assert 0.4 < input_seconds - seconds < input_seconds, (input_seconds, seconds)
finally:
    screenshot("last-screen")
    (OUTPUT / "logcat.txt").write_text(adb("logcat", "-d", "-t", "2500", check=False))
