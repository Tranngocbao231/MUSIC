"""Gửi lệnh vào cổng mà widget dùng, lúc app nằm nền trên máy giả lập (xem .github/workflows/kiem-thu.yml).

Dùng: DEVICE=<mã máy> lenh_nen.py lenh | doi-chung
  lenh       từng nút của widget, rồi tạm dừng lâu ở nền và bấm phát lại
  doi-chung  cũng tạm dừng lâu nhưng tắt phần giữ app, để biết máy giả lập có cho app ngủ như iPhone thật không
"""
import json
import os
import socket
import subprocess
import sys
import time

APP = "com.duoplay.app"
PAUSE = 45  # app chỉ được iOS cho thêm khoảng 8 giây sau khi hết tiếng
FIRST, SECOND = "Bài thử số 1", "Bài thử số 2"


def simctl(command, *words):
    subprocess.run(["xcrun", "simctl", command, os.environ["DEVICE"], *words], check=True)


def ask(word):
    # Máy giả lập dùng chung mạng với máy Mac nên nối thẳng vào cổng của app được.
    with socket.create_connection(("127.0.0.1", 47823), timeout=15) as link:
        link.sendall(word.encode())
        data = b""
        while chunk := link.recv(1 << 16):
            data += chunk
    track = json.loads(data)["track"]
    return track["title"], track["isPlaying"]


def try_ask(word):
    try:
        return ask(word)
    except (OSError, ValueError) as error:
        return repr(error)


def expect(name, wanted, seconds=20):
    end, seen = time.time() + seconds, None
    while time.time() < end:
        seen = try_ask("now")
        if seen == wanted:
            print("ĐẠT", name, seen, flush=True)
            return
        time.sleep(1)
    sys.exit(f"HỎNG {name}: cần {wanted}, nhận {seen}")


def open_in_background(*options):
    simctl("launch", APP, "--demo", *options)
    expect("mở app", (FIRST, True), 240)  # máy của GitHub có lúc mất gần hai phút mới vẽ xong màn hình đầu
    simctl("launch", "com.apple.Preferences")
    time.sleep(5)
    expect("app nằm nền", (FIRST, True))


def plays_after_long_pause():
    print("trả lời ngay:", ask("toggle"), flush=True)
    expect("dừng", (FIRST, False))
    time.sleep(PAUSE)
    start = time.time()
    answer = try_ask("toggle")
    print(f"Bấm phát sau {PAUSE} giây tạm dừng: {time.time() - start:.1f} giây sau nhận {answer}", flush=True)
    return answer == (FIRST, True)


def save_stack():
    """App không trả lời: ghi lại nó đang kẹt ở đâu. Máy giả lập chạy app như một chương trình của Mac."""
    pid = subprocess.run(["pgrep", "-x", "DuoPlay"], capture_output=True, text=True).stdout.split()
    if pid:
        subprocess.run(["sudo", "sample", pid[0], "2", "-file", "ket-qua/ket.txt"], capture_output=True)
        subprocess.run(["sudo", "chmod", "a+r", "ket-qua/ket.txt"])


def main(part):
    if part == "doi-chung":
        open_in_background("--khong-giu-app")
        print("KẾT QUẢ đối chứng: app", "vẫn thức" if plays_after_long_pause() else "đã ngủ", flush=True)
        return
    open_in_background()
    for name, word, wanted in [("Dừng", "toggle", (FIRST, False)), ("Phát", "toggle", (FIRST, True)),
                               ("Bài tiếp theo", "next", (SECOND, True)), ("Bài trước", "previous", (FIRST, True))]:
        print("trả lời ngay:", ask(word), flush=True)
        expect(name, wanted)
    if not plays_after_long_pause():
        sys.exit("HỎNG: tạm dừng lâu thì app ngủ mất")
    expect("vẫn đang phát", (FIRST, True))


try:
    main(sys.argv[1])
except BaseException:
    save_stack()
    raise
