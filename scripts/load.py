#!/usr/bin/env python3
"""A small keep-alive load generator, so the numbers in the README can be reproduced.

    scripts/load.py 8080 /healthz --conc 8 --seconds 3
    scripts/load.py 8080 /admin --cookie "keel_session=…"
    scripts/load.py 8080 /api/status --path-api          # just the JSON API

It reads every response to the end (chunked or not) before timing the next one, so the number it
prints is the server's work and not the socket's buffering. Percentiles are over every request.
"""

import argparse
import asyncio
import statistics
import time


async def worker(host, port, path, cookie, deadline, out):
    reader, writer = await asyncio.open_connection(host, port)
    head = f"GET {path} HTTP/1.1\r\nHost: {host}:{port}\r\nConnection: keep-alive\r\n"
    if cookie:
        head += f"Cookie: {cookie}\r\n"
    head += "\r\n"
    latencies = []
    statuses = {}
    while time.monotonic() < deadline:
        started = time.monotonic()
        writer.write(head.encode())
        await writer.drain()
        status_line = await reader.readline()
        if not status_line:
            break
        status = status_line.split(b" ")[1].decode()
        length = 0
        chunked = False
        while True:
            line = await reader.readline()
            if line in (b"\r\n", b"\n", b""):
                break
            low = line.lower()
            if low.startswith(b"content-length:"):
                length = int(line.split(b":")[1])
            elif low.startswith(b"transfer-encoding:") and b"chunked" in low:
                chunked = True
        if chunked:
            while True:
                size_line = await reader.readline()
                size = int(size_line.split(b";")[0].strip() or b"0", 16)
                if size == 0:
                    await reader.readline()
                    break
                await reader.readexactly(size + 2)
        elif length:
            await reader.readexactly(length)
        latencies.append((time.monotonic() - started) * 1000.0)
        statuses[status] = statuses.get(status, 0) + 1
    writer.close()
    out.append((latencies, statuses))


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("port", type=int)
    parser.add_argument("path")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--conc", type=int, default=8)
    parser.add_argument("--seconds", type=float, default=3.0)
    parser.add_argument("--cookie", default="")
    args = parser.parse_args()

    deadline = time.monotonic() + args.seconds
    out = []
    await asyncio.gather(*[
        worker(args.host, args.port, args.path, args.cookie, deadline, out)
        for _ in range(args.conc)
    ])
    latencies = [ms for pair in out for ms in pair[0]]
    statuses = {}
    for _, seen in out:
        for code, count in seen.items():
            statuses[code] = statuses.get(code, 0) + count
    total = len(latencies)
    if total == 0:
        print(f"{args.path}: no responses")
        return
    latencies.sort()
    p50 = latencies[total // 2]
    p95 = latencies[min(total - 1, int(total * 0.95))]
    print(
        f"{args.path}  conc={args.conc}  {total / args.seconds:.0f} req/s  "
        f"{total} requests in {args.seconds:.1f}s  p50={p50:.2f}ms  p95={p95:.2f}ms  "
        f"max={latencies[-1]:.1f}ms  mean={statistics.fmean(latencies):.2f}ms  "
        f"status={statuses}"
    )


if __name__ == "__main__":
    asyncio.run(main())
