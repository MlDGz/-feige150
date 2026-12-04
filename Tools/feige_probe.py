#!/usr/bin/env python3
"""南方飞戈 150 / Erya 投屏协议探针（纯标准库）。

用法（电脑或 Termux 连上车机 Wi-Fi 后）：
    python feige_probe.py scan
    python feige_probe.py mirror --video-port 11111
    python feige_probe.py mirror --video-port 11114
    python feige_probe.py control --seconds 30
    python feige_probe.py sniff
    python feige_probe.py all

默认车机：192.168.1.1，端口 11111（画面）/ 11113（控制）/ 11114（辅助）。

协议（与 CarWithin 的 EryaProtocol 一致）：
    帧头：AA BB CC <func> 00 00 00 00 <u32 LE payload 长度> <payload>
    func=4  MIRROR_START，payload = u16 short + u16 long（如 480、640）
    车机回 "OK" + 11 字节：offset 4..5 宽，6..7 高，9..10 编码（420=JPEG）
    车机也可能回 AA BB CC 0F <u32 LE JSON 长度> <JSON>
    func=7  JPEG，payload = u32 LE 毫秒 + JPEG 数据
控制帧（11113）：45 59 ("EY") + u32 BE JSON 长度 + u32 BE 附加长度 + JSON
"""

import argparse
import base64
import json
import socket
import struct
import sys
import time

DEFAULT_HOST = "192.168.1.1"
DEFAULT_VIDEO = 11111
DEFAULT_CONTROL = 11113
DEFAULT_AUX = 11114

BLACK_JPEG_B64 = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA0JCgsKCA0LCgsODg0PEyAVExISEyccHhcgLikxMC4pLSwzOko+MzZGNywtQFdBRkxOUlNSMj5aYVpQYEpRUk//2wBDAQ4ODhMREyYVFSZPNS01T09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0//wAARCAKAAeADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDziiiirJCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA//Z"


def log(*args):
    print(*args, flush=True)


def recv_exact(sock, count):
    buf = b""
    while len(buf) < count:
        chunk = sock.recv(count - len(buf))
        if not chunk:
            raise ConnectionError("对端关闭连接")
        buf += chunk
    return buf


def packet(function, payload=b""):
    return b"\xaa\xbb\xcc" + bytes([function]) + b"\x00\x00\x00\x00" + struct.pack("<I", len(payload)) + payload


def mirror_start(width=640, height=480):
    short, long = min(width, height), max(width, height)
    return packet(4, struct.pack("<HH", short, long))


def jpeg_packet(jpeg, milliseconds):
    return packet(7, struct.pack("<I", milliseconds) + jpeg)


def read_mirror_reply(sock, timeout=3.0):
    sock.settimeout(timeout)
    head = recv_exact(sock, 2)
    if head == b"OK":
        body = recv_exact(sock, 11)
        width, height, encoding = struct.unpack_from("<HH", body, 4)[0], struct.unpack_from("<H", body, 6)[0], struct.unpack_from("<H", body, 9)[0]
        return {"kind": "ok", "width": (width + 1) & ~1, "height": (height + 1) & ~1, "encoding": encoding, "raw": body.hex()}
    if head == b"\xaa\xbb":
        header = recv_exact(sock, 10)
        if header[0] != 0xCC:
            return {"kind": "unknown", "raw": (head + header).hex()}
        length = struct.unpack_from("<I", header, 6)[0]
        if not 0 < length <= 65536:
            return {"kind": "unknown", "raw": (head + header).hex(), "length": length}
        body = recv_exact(sock, length)
        try:
            return {"kind": "json", "json": json.loads(body.decode("utf-8", "replace"))}
        except Exception:
            return {"kind": "json-raw", "text": body.decode("utf-8", "replace")}
    return {"kind": "unknown", "raw": head.hex()}


def probe_tcp(host, port, timeout=1.5):
    started = time.time()
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True, int((time.time() - started) * 1000), ""
    except Exception as exc:
        return False, int((time.time() - started) * 1000), str(exc)


def cmd_scan(args):
    log(f"车机 {args.host} 端口探测")
    ports = [("画面", args.video_port), ("控制", args.control_port), ("辅助", args.aux_port)]
    for name, port in ports:
        ok, ms, err = probe_tcp(args.host, port)
        log(f"  {name:4s} {port:5d}  {'开放' if ok else '关闭/拒绝'}  {ms}ms {err}")


def cmd_mirror(args):
    jpeg = None
    if args.image:
        jpeg = open(args.image, "rb").read()
    elif not args.no_image:
        jpeg = base64.b64decode(BLACK_JPEG_B64)
    log(f"连接 {args.host}:{args.video_port} 发送 MIRROR_START {args.width}x{args.height}")
    try:
        sock = socket.create_connection((args.host, args.video_port), timeout=3)
    except Exception as exc:
        log(f"连接失败：{exc}")
        return 1
    sock.settimeout(args.timeout)
    try:
        sock.sendall(mirror_start(args.width, args.height))
        reply = read_mirror_reply(sock, args.timeout)
        log("车机回应：", json.dumps(reply, ensure_ascii=False))
        if reply.get("kind") != "ok":
            log("没有拿到 OK 参数：这条端口可能不是画面通道，或车机还没进投屏等待页。")
            return 2
        if reply["encoding"] != 420:
            log(f"编码 {reply['encoding']} 不是 JPEG(420)，CarWithin 的 Erya 实现只支持 420。")
            return 3
        if jpeg is None:
            log("只握手，不发图（--no-image）。")
            return 0
        log(f"开始发送 {args.frames} 帧 JPEG（{len(jpeg)} 字节），等待 ACK…")
        started = time.time()
        sent = 0
        for index in range(args.frames):
            sock.sendall(jpeg_packet(jpeg, int((time.time() - started) * 1000)))
            sent += 1
            try:
                ack = read_mirror_reply(sock, args.timeout)
                log(f"  帧 {index + 1}: {json.dumps(ack, ensure_ascii=False)}")
                if ack.get("kind") == "json" and "ack" not in ack.get("json", {}):
                    log("  收到非 ACK JSON，继续。")
            except socket.timeout:
                log(f"  帧 {index + 1}: 等 ACK 超时")
            time.sleep(max(0.0, 1.0 / args.fps))
        log(f"完成：发出 {sent} 帧。车机仍保持连接说明画面通道工作正常。")
        return 0
    except Exception as exc:
        log(f"协议失败：{exc}")
        return 4
    finally:
        sock.close()


def read_control_frame(sock, timeout):
    sock.settimeout(timeout)
    if recv_exact(sock, 2) != b"EY":
        raise ValueError("控制帧头不是 EY")
    header = recv_exact(sock, 8)
    json_length, extra_length = struct.unpack(">II", header)
    if not 0 < json_length <= 65536 or extra_length > 2 * 1024 * 1024:
        raise ValueError(f"控制长度异常 json={json_length} extra={extra_length}")
    body = recv_exact(sock, json_length)
    if extra_length:
        recv_exact(sock, extra_length)
    return json.loads(body.decode("utf-8", "replace"))


def cmd_control(args):
    log(f"监听 {args.host}:{args.control_port} 控制通道 {args.seconds}s（在仪表上点按/滑动可看到事件）")
    try:
        sock = socket.create_connection((args.host, args.control_port), timeout=3)
    except Exception as exc:
        log(f"连接失败：{exc}")
        return 1
    deadline = time.time() + args.seconds
    try:
        while time.time() < deadline:
            try:
                event = read_control_frame(sock, max(0.5, deadline - time.time()))
            except socket.timeout:
                continue
            keys = ",".join(sorted(event.keys()))
            fun = event.get("fun", "")
            kind = event.get("type", "")
            log(f"  fun={fun!r} type={kind!r} keys=[{keys}]")
            if args.verbose:
                log("   ", json.dumps(event, ensure_ascii=False)[:800])
        return 0
    except Exception as exc:
        log(f"控制通道结束：{exc}")
        return 2
    finally:
        sock.close()


def cmd_sniff(args):
    for name, port in (("画面", args.video_port), ("控制", args.control_port), ("辅助", args.aux_port)):
        log(f"\n== {name} {args.host}:{port} ==")
        try:
            sock = socket.create_connection((args.host, port), timeout=2)
        except Exception as exc:
            log(f"  连接失败：{exc}")
            continue
        sock.settimeout(1.0)
        try:
            data = sock.recv(64)
            if data:
                log("  首包:", data.hex(" "), "|", "".join(chr(b) if 32 <= b < 127 else "." for b in data))
            else:
                log("  连接后对端立刻关闭（可能要求先发握手）")
        except socket.timeout:
            log("  1 秒内没有主动下发数据（正常：画面通道要等 MIRROR_START）")
        finally:
            sock.close()


def add_common(p):
    p.add_argument("--host", default=argparse.SUPPRESS)
    p.add_argument("--video-port", type=int, default=argparse.SUPPRESS)
    p.add_argument("--control-port", type=int, default=argparse.SUPPRESS)
    p.add_argument("--aux-port", type=int, default=argparse.SUPPRESS)
    return p


def main():
    parser = argparse.ArgumentParser(description="南方飞戈 / Erya 投屏探针")
    parser.add_argument("--host", default=DEFAULT_HOST)
    parser.add_argument("--video-port", type=int, default=DEFAULT_VIDEO)
    parser.add_argument("--control-port", type=int, default=DEFAULT_CONTROL)
    parser.add_argument("--aux-port", type=int, default=DEFAULT_AUX)
    sub = parser.add_subparsers(dest="command", required=True)
    add_common(sub.add_parser("scan")).set_defaults(func=cmd_scan)

    mirror = sub.add_parser("mirror")
    add_common(mirror)
    mirror.add_argument("--width", type=int, default=640)
    mirror.add_argument("--height", type=int, default=480)
    mirror.add_argument("--frames", type=int, default=30)
    mirror.add_argument("--fps", type=float, default=5)
    mirror.add_argument("--timeout", type=float, default=2.0)
    mirror.add_argument("--image", help="自定义 JPEG 路径")
    mirror.add_argument("--no-image", action="store_true", help="只握手，不发图")
    mirror.set_defaults(func=cmd_mirror)

    control = sub.add_parser("control")
    add_common(control)
    control.add_argument("--seconds", type=float, default=30)
    control.add_argument("--verbose", action="store_true")
    control.set_defaults(func=cmd_control)

    add_common(sub.add_parser("sniff")).set_defaults(func=cmd_sniff)

    all_cmd = sub.add_parser("all")
    add_common(all_cmd)
    all_cmd.add_argument("--seconds", type=float, default=15)
    all_cmd.set_defaults(func=None)

    args = parser.parse_args()
    if args.command == "all":
        cmd_scan(args)
        args.no_image = False
        args.image = None
        args.width, args.height, args.frames, args.fps, args.timeout = 640, 480, 10, 5, 2.0
        rc = cmd_mirror(args)
        args.seconds, args.verbose = args.seconds, False
        cmd_control(args)
        return rc
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
