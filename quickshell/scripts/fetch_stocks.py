#!/usr/bin/env python3
"""Fetch live stock quotes + 5-day close sparklines via Yahoo Finance public chart endpoint.

Usage:
  fetch_stocks.py AAPL NVDA MSFT TSLA SPY
"""
from __future__ import annotations

import concurrent.futures
import json
import sys
import urllib.parse
import urllib.request


UA = "Mozilla/5.0"


def fetch_one(symbol: str) -> dict | None:
    sym = symbol.strip().upper()
    if not sym:
        return None
    payload = None
    for host in ("query1.finance.yahoo.com", "query2.finance.yahoo.com"):
        url = f"https://{host}/v8/finance/chart/{urllib.parse.quote(sym)}?range=5d&interval=1d"
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=6) as resp:
                payload = json.loads(resp.read().decode("utf-8", "replace"))
                break
        except Exception:
            continue
    if not payload:
        return None

    try:
        res = (payload.get("chart") or {}).get("result") or []
        if not res:
            return None
        item = res[0]
        meta = item.get("meta") or {}
        price = meta.get("regularMarketPrice")
        prev = meta.get("chartPreviousClose") or meta.get("previousClose")
        if price is None:
            return None
        price_f = float(price)
        prev_f = float(prev) if prev else price_f
        diff = price_f - prev_f
        pct = (diff / prev_f * 100.0) if prev_f > 0 else 0.0

        quotes = ((item.get("indicators") or {}).get("quote") or [{}])[0]
        raw_closes = quotes.get("close") or []
        spark = [round(float(v), 2) for v in raw_closes if isinstance(v, (int, float))]
        if not spark or spark[-1] != round(price_f, 2):
            spark.append(round(price_f, 2))

        return {
            "symbol": str(meta.get("symbol") or sym),
            "name": str(meta.get("shortName") or meta.get("longName") or sym),
            "currency": str(meta.get("currency") or "USD"),
            "price": round(price_f, 2),
            "change": round(diff, 2),
            "pct": round(pct, 2),
            "spark": spark[-8:],
        }
    except Exception:
        return None


def main() -> None:
    raw_args = sys.argv[1:]
    symbols: list[str] = []
    for a in raw_args:
        for part in a.split(","):
            s = part.strip().upper()
            if s and s not in symbols:
                symbols.append(s)
    symbols = symbols[:8]
    if not symbols:
        print(json.dumps({"ok": False, "rows": []}))
        return

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(fetch_one, symbols))

    rows = [r for r in results if r is not None]
    print(json.dumps({"ok": len(rows) > 0, "rows": rows}))


if __name__ == "__main__":
    main()
