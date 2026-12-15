#!/usr/bin/env python3
"""
Reticle Shell — Zero-Key Market Data Engine (Crypto & Stocks)
Pure Python 3 stdlib (zero external dependencies).

Usage:
  market_data.py crypto <SYMBOLS_CSV> <TIMEFRAME> <CURRENCY>
  market_data.py stocks <SYMBOLS_CSV> <TIMEFRAME>
"""

import concurrent.futures
import json
import math
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REQUEST_TIMEOUT = 8
USER_AGENT = "Mozilla/5.0"
YAHOO_USER_AGENTS = (
    "Mozilla/5.0",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15",
)

CRYPTO_NAMES = {
    "BTC": "Bitcoin",
    "ETH": "Ethereum",
    "SOL": "Solana",
    "XRP": "XRP",
    "ADA": "Cardano",
    "DOGE": "Dogecoin",
    "BNB": "BNB",
    "AVAX": "Avalanche",
    "LINK": "Chainlink",
    "SUI": "Sui",
    "DOT": "Polkadot",
    "TON": "Toncoin",
    "LTC": "Litecoin",
    "BCH": "Bitcoin Cash",
    "SHIB": "Shiba Inu",
    "UNI": "Uniswap",
    "ATOM": "Cosmos",
    "NEAR": "NEAR Protocol",
    "APT": "Aptos",
    "ARB": "Arbitrum",
    "OP": "Optimism",
    "MATIC": "Polygon",
    "POL": "Polygon",
    "TRX": "TRON",
    "XLM": "Stellar",
    "HBAR": "Hedera",
    "ICP": "Internet Computer",
    "FIL": "Filecoin",
    "VET": "VeChain",
    "ALGO": "Algorand",
    "AAVE": "Aave",
    "MKR": "Maker",
    "INJ": "Injective",
    "RUNE": "THORChain",
    "RNDR": "Render",
    "RENDER": "Render",
    "FET": "Fetch.ai",
    "PEPE": "Pepe",
    "WIF": "dogwifhat",
    "BONK": "Bonk",
    "XMR": "Monero",
    "KAS": "Kaspa",
    "TAO": "Bittensor",
    "SEI": "Sei",
    "TIA": "Celestia",
    "STX": "Stacks",
    "USDT": "Tether",
    "USDC": "USD Coin",
}

COINGECKO_IDS = {
    "BTC": "bitcoin",
    "ETH": "ethereum",
    "SOL": "solana",
    "XRP": "ripple",
    "ADA": "cardano",
    "DOGE": "dogecoin",
    "BNB": "binancecoin",
    "AVAX": "avalanche-2",
    "LINK": "chainlink",
    "SUI": "sui",
    "DOT": "polkadot",
    "TON": "the-open-network",
    "LTC": "litecoin",
    "BCH": "bitcoin-cash",
    "SHIB": "shiba-inu",
    "UNI": "uniswap",
    "ATOM": "cosmos",
    "NEAR": "near",
    "APT": "aptos",
    "ARB": "arbitrum",
    "OP": "optimism",
    "MATIC": "matic-network",
    "POL": "polygon-ecosystem-token",
    "TRX": "tron",
    "XLM": "stellar",
    "HBAR": "hedera-hashgraph",
    "ICP": "internet-computer",
    "FIL": "filecoin",
    "VET": "vechain",
    "ALGO": "algorand",
    "AAVE": "aave",
    "MKR": "maker",
    "INJ": "injective-protocol",
    "RUNE": "thorchain",
    "RNDR": "render-token",
    "RENDER": "render-token",
    "FET": "fetch-ai",
    "PEPE": "pepe",
    "WIF": "dogwifcoin",
    "BONK": "bonk",
    "XMR": "monero",
    "KAS": "kaspa",
    "TAO": "bittensor",
    "SEI": "sei-network",
    "TIA": "celestia",
    "STX": "blockstack",
}

KRAKEN_BASES = {
    "BTC": "XBT",
    "DOGE": "XDG",
}

BINANCE_TF = {
    "1D": ("15m", 96),
    "1W": ("2h", 84),
    "1M": ("6h", 120),
    "3M": ("1d", 90),
    "1Y": ("3d", 122),
}

KRAKEN_TF = {
    "1D": (15, 24 * 3600),
    "1W": (60, 7 * 24 * 3600),
    "1M": (240, 30 * 24 * 3600),
    "3M": (1440, 90 * 24 * 3600),
    "1Y": (10080, 365 * 24 * 3600),
}

COINGECKO_DAYS = {
    "1D": "1",
    "1W": "7",
    "1M": "30",
    "3M": "90",
    "1Y": "365",
}

YAHOO_TF = {
    "1D": ("1d", "5m"),
    "1W": ("5d", "30m"),
    "1M": ("1mo", "1d"),
    "3M": ("3mo", "1d"),
    "1Y": ("1y", "1wk"),
}


def now_ms():
    return int(time.time() * 1000)


def safe_float(val, default=0.0):
    if val is None:
        return default
    try:
        num = float(val)
        return num if math.isfinite(num) else default
    except (TypeError, ValueError):
        return default


def http_get_json(url, headers=None, timeout=REQUEST_TIMEOUT):
    req_headers = {
        "User-Agent": USER_AGENT,
        "Accept": "application/json",
    }
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, headers=req_headers, method="GET")
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read().decode("utf-8", errors="replace")
        return json.loads(raw)


def parse_symbols(csv_str):
    seen = set()
    out = []
    for part in str(csv_str or "").split(","):
        sym = part.strip().upper()
        if sym and sym not in seen:
            seen.add(sym)
            out.append(sym)
    return out


def downsample_series(series, max_points=120):
    if not series or len(series) <= max_points:
        return series
    n = len(series)
    step = (n - 1) / float(max_points - 1)
    result = []
    for i in range(max_points - 1):
        idx = int(round(i * step))
        result.append(series[idx])
    result.append(series[-1])
    return result


# =============================================================================
# CRYPTO ENGINE (Binance Vision Primary -> Kraken / CoinGecko Fallback)
# =============================================================================

def fetch_eur_usdt_rate():
    try:
        data = http_get_json(
            "https://data-api.binance.vision/api/v3/ticker/price?symbol=EURUSDT"
        )
        rate = safe_float(data.get("price"), 0.0)
        if rate > 0.1:
            return rate
    except Exception:
        pass
    try:
        data = http_get_json("https://api.kraken.com/0/public/Ticker?pair=EURUSD")
        res = data.get("result") or {}
        for _, v in res.items():
            rate = safe_float((v.get("c") or [0])[0], 0.0)
            if rate > 0.1:
                return rate
    except Exception:
        pass
    return 1.08


def fetch_crypto_binance(symbol, timeframe, currency, eur_usdt_rate):
    interval, limit = BINANCE_TF.get(timeframe, BINANCE_TF["1D"])
    pairs_to_try = []
    if currency == "EUR":
        pairs_to_try.append((f"{symbol}EUR", 1.0))
        pairs_to_try.append((f"{symbol}USDT", 1.0 / eur_usdt_rate))
    else:
        pairs_to_try.append((f"{symbol}USDT", 1.0))
        pairs_to_try.append((f"{symbol}USDC", 1.0))

    for pair, scale in pairs_to_try:
        try:
            q_pair = urllib.parse.quote(pair)
            ticker_url = (
                f"https://data-api.binance.vision/api/v3/ticker/24hr?symbol={q_pair}"
            )
            klines_url = (
                f"https://data-api.binance.vision/api/v3/klines"
                f"?symbol={q_pair}&interval={interval}&limit={limit}"
            )
            ticker = http_get_json(ticker_url)
            klines = http_get_json(klines_url)
            if not isinstance(ticker, dict) or "lastPrice" not in ticker:
                continue
            if not isinstance(klines, list) or len(klines) == 0:
                continue

            price = safe_float(ticker.get("lastPrice")) * scale
            if price <= 0.0:
                continue
            high24h = safe_float(ticker.get("highPrice")) * scale
            low24h = safe_float(ticker.get("lowPrice")) * scale
            vol24h = safe_float(ticker.get("quoteVolume")) * scale
            change24h_abs = safe_float(ticker.get("priceChange")) * scale
            change24h_pct = safe_float(ticker.get("priceChangePercent"))

            series = []
            for k in klines:
                if not isinstance(k, list) or len(k) < 5:
                    continue
                ts = int(safe_float(k[6] if len(k) > 6 else k[0]))
                close_p = safe_float(k[4]) * scale
                if ts > 0 and close_p > 0.0:
                    series.append({"t": ts, "p": round(close_p, 8)})

            if not series:
                continue
            series[-1]["p"] = round(price, 8)
            series = downsample_series(series, 120)

            if timeframe == "1D":
                change_abs = change24h_abs
                change_pct = change24h_pct
                ref_price = price - change_abs
                if ref_price <= 0.0:
                    ref_price = series[0]["p"]
            else:
                ref_price = series[0]["p"]
                change_abs = price - ref_price
                change_pct = (
                    (change_abs / ref_price) * 100.0 if ref_price > 0.0 else 0.0
                )

            return {
                "symbol": symbol,
                "name": CRYPTO_NAMES.get(symbol, symbol),
                "currency": currency,
                "price": round(price, 8),
                "referencePrice": round(ref_price, 8),
                "changeAbs": round(change_abs, 8),
                "changePct": round(change_pct, 4),
                "change24hAbs": round(change24h_abs, 8),
                "change24hPct": round(change24h_pct, 4),
                "high24h": round(high24h, 8),
                "low24h": round(low24h, 8),
                "volume24h": round(vol24h, 2),
                "source": "binance",
                "series": series,
            }
        except urllib.error.HTTPError as exc:
            if exc.code in (400, 404):
                continue
            return None
        except Exception:
            continue
    return None


def fetch_crypto_kraken(symbol, timeframe, currency):
    base = KRAKEN_BASES.get(symbol, symbol)
    quote = "EUR" if currency == "EUR" else "USD"
    pair = f"{base}{quote}"
    interval_min, span_sec = KRAKEN_TF.get(timeframe, KRAKEN_TF["1D"])
    since = int(time.time()) - span_sec

    try:
        q_pair = urllib.parse.quote(pair)
        ticker_data = http_get_json(
            f"https://api.kraken.com/0/public/Ticker?pair={q_pair}"
        )
        if ticker_data.get("error"):
            return None
        t_res = ticker_data.get("result") or {}
        if not t_res:
            return None
        t_entry = next(iter(t_res.values()))

        ohlc_data = http_get_json(
            f"https://api.kraken.com/0/public/OHLC?pair={q_pair}&interval={interval_min}&since={since}"
        )
        o_res = ohlc_data.get("result") or {}
        candles = []
        for k, v in o_res.items():
            if k != "last" and isinstance(v, list):
                candles = v
                break
        if not candles:
            return None

        price = safe_float((t_entry.get("c") or [0])[0])
        if price <= 0.0:
            return None
        open24h = safe_float(t_entry.get("o"))
        high24h = safe_float((t_entry.get("h") or [0, 0])[1])
        low24h = safe_float((t_entry.get("l") or [0, 0])[1])
        vol_base = safe_float((t_entry.get("v") or [0, 0])[1])
        vwap = safe_float((t_entry.get("p") or [0, 0])[1], price)
        vol24h = vol_base * (vwap if vwap > 0 else price)

        series = []
        for c in candles:
            if not isinstance(c, list) or len(c) < 5:
                continue
            ts_ms = int(safe_float(c[0]) * 1000)
            close_p = safe_float(c[4])
            if ts_ms > 0 and close_p > 0.0:
                series.append({"t": ts_ms, "p": round(close_p, 8)})

        if not series:
            return None
        series[-1]["p"] = round(price, 8)
        series = downsample_series(series, 120)

        change24h_abs = price - open24h if open24h > 0 else 0.0
        change24h_pct = (
            (change24h_abs / open24h) * 100.0 if open24h > 0 else 0.0
        )

        if timeframe == "1D":
            ref_price = open24h if open24h > 0 else series[0]["p"]
            change_abs = price - ref_price
            change_pct = (change_abs / ref_price) * 100.0 if ref_price > 0 else 0.0
        else:
            ref_price = series[0]["p"]
            change_abs = price - ref_price
            change_pct = (change_abs / ref_price) * 100.0 if ref_price > 0 else 0.0

        return {
            "symbol": symbol,
            "name": CRYPTO_NAMES.get(symbol, symbol),
            "currency": currency,
            "price": round(price, 8),
            "referencePrice": round(ref_price, 8),
            "changeAbs": round(change_abs, 8),
            "changePct": round(change_pct, 4),
            "change24hAbs": round(change24h_abs, 8),
            "change24hPct": round(change24h_pct, 4),
            "high24h": round(high24h, 8),
            "low24h": round(low24h, 8),
            "volume24h": round(vol24h, 2),
            "source": "kraken",
            "series": series,
        }
    except Exception:
        return None


def fetch_crypto_coingecko(symbol, timeframe, currency):
    cg_id = COINGECKO_IDS.get(symbol)
    if not cg_id:
        return None
    vs = currency.lower()
    days = COINGECKO_DAYS.get(timeframe, "1")
    try:
        price_url = (
            f"https://api.coingecko.com/api/v3/simple/price"
            f"?ids={urllib.parse.quote(cg_id)}&vs_currencies={vs}"
            f"&include_24hr_vol=true&include_24hr_change=true"
        )
        chart_url = (
            f"https://api.coingecko.com/api/v3/coins/{urllib.parse.quote(cg_id)}"
            f"/market_chart?vs_currency={vs}&days={days}"
        )
        p_data = http_get_json(price_url).get(cg_id) or {}
        c_data = http_get_json(chart_url)
        prices = c_data.get("prices") or []
        if not prices:
            return None

        series = []
        for row in prices:
            if isinstance(row, list) and len(row) >= 2:
                ts = int(safe_float(row[0]))
                val = safe_float(row[1])
                if ts > 0 and val > 0.0:
                    series.append({"t": ts, "p": round(val, 8)})
        if not series:
            return None

        price = safe_float(p_data.get(vs), series[-1]["p"])
        series[-1]["p"] = round(price, 8)
        series = downsample_series(series, 120)

        ps = [pt["p"] for pt in series]
        high24h = max(ps)
        low24h = min(ps)
        vol24h = safe_float(p_data.get(f"{vs}_24h_vol"), 0.0)
        change24h_pct = safe_float(p_data.get(f"{vs}_24h_change"), 0.0)
        change24h_abs = (
            price - (price / (1.0 + change24h_pct / 100.0))
            if abs(1.0 + change24h_pct / 100.0) > 1e-6
            else 0.0
        )

        ref_price = series[0]["p"]
        if timeframe == "1D" and change24h_pct != 0.0:
            change_abs = change24h_abs
            change_pct = change24h_pct
            ref_price = price - change_abs
        else:
            change_abs = price - ref_price
            change_pct = (change_abs / ref_price) * 100.0 if ref_price > 0 else 0.0

        return {
            "symbol": symbol,
            "name": CRYPTO_NAMES.get(symbol, symbol),
            "currency": currency,
            "price": round(price, 8),
            "referencePrice": round(ref_price, 8),
            "changeAbs": round(change_abs, 8),
            "changePct": round(change_pct, 4),
            "change24hAbs": round(change24h_abs, 8),
            "change24hPct": round(change24h_pct, 4),
            "high24h": round(high24h, 8),
            "low24h": round(low24h, 8),
            "volume24h": round(vol24h, 2),
            "source": "coingecko",
            "series": series,
        }
    except Exception:
        return None


def fetch_one_crypto(symbol, timeframe, currency, eur_usdt_rate):
    asset = fetch_crypto_binance(symbol, timeframe, currency, eur_usdt_rate)
    if asset:
        return asset
    asset = fetch_crypto_kraken(symbol, timeframe, currency)
    if asset:
        return asset
    return fetch_crypto_coingecko(symbol, timeframe, currency)


def run_crypto(symbols_csv, timeframe, currency):
    symbols = parse_symbols(symbols_csv)
    tf = str(timeframe or "1D").strip().upper()
    if tf not in BINANCE_TF:
        tf = "1D"
    cur = str(currency or "USD").strip().upper()
    if cur not in ("USD", "EUR"):
        cur = "USD"

    if not symbols:
        return {
            "status": "error",
            "error": "No crypto symbols provided",
            "currency": cur,
            "timeframe": tf,
            "updatedAtMs": now_ms(),
            "assets": [],
        }

    eur_usdt_rate = fetch_eur_usdt_rate() if cur == "EUR" else 1.0
    results_map = {}

    with concurrent.futures.ThreadPoolExecutor(max_workers=min(6, len(symbols))) as ex:
        fut_map = {
            ex.submit(fetch_one_crypto, sym, tf, cur, eur_usdt_rate): sym
            for sym in symbols
        }
        for fut in concurrent.futures.as_completed(fut_map):
            sym = fut_map[fut]
            try:
                res = fut.result()
                if res:
                    results_map[sym] = res
            except Exception:
                pass

    assets = [results_map[s] for s in symbols if s in results_map]
    return {
        "status": "ok" if assets else "error",
        "error": "" if assets else "Unable to fetch crypto market data",
        "currency": cur,
        "timeframe": tf,
        "updatedAtMs": now_ms(),
        "assets": assets,
    }


# =============================================================================
# STOCKS ENGINE (Yahoo Finance Public v8 Chart API: query1 -> query2 Fallback)
# =============================================================================

def derive_market_state(meta):
    explicit = str(meta.get("marketState") or "").strip().upper()
    if explicit in ("REGULAR", "PRE", "POST", "CLOSED"):
        return explicit
    if explicit == "PREPRE":
        return "PRE"
    if explicit in ("POSTPOST", "AFTERHOURS"):
        return "POST"

    periods = meta.get("currentTradingPeriod")
    if isinstance(periods, dict):
        now_s = int(time.time())
        for state_name, key in (("REGULAR", "regular"), ("PRE", "pre"), ("POST", "post")):
            p = periods.get(key)
            if isinstance(p, dict):
                start = int(safe_float(p.get("start"), 0))
                end = int(safe_float(p.get("end"), 0))
                if start > 0 and end > start and start <= now_s <= end:
                    return state_name
    return "CLOSED"


def fetch_one_stock(symbol, timeframe):
    rng, interval = YAHOO_TF.get(timeframe, YAHOO_TF["1D"])
    q_sym = urllib.parse.quote(symbol)
    hosts = ("query1.finance.yahoo.com", "query2.finance.yahoo.com")

    payload = None
    for ua in YAHOO_USER_AGENTS:
        for host in hosts:
            url = (
                f"https://{host}/v8/finance/chart/{q_sym}"
                f"?range={rng}&interval={interval}&includePrePost=false&events=div%2Csplits"
            )
            try:
                data = http_get_json(url, headers={"User-Agent": ua})
                chart = data.get("chart") or {}
                res_list = chart.get("result") or []
                if res_list and isinstance(res_list[0], dict):
                    payload = res_list[0]
                    break
            except urllib.error.HTTPError as exc:
                if exc.code == 404:
                    return None
                continue
            except Exception:
                continue
        if payload:
            break

    if not payload:
        return None

    meta = payload.get("meta") or {}
    timestamps = payload.get("timestamp") or []
    indicators = (payload.get("indicators") or {}).get("quote") or []
    quote = indicators[0] if indicators and isinstance(indicators[0], dict) else {}
    closes = quote.get("close") or []
    opens = quote.get("open") or []
    highs = quote.get("high") or []
    lows = quote.get("low") or []
    volumes = quote.get("volume") or []

    series = []
    n = min(len(timestamps), len(closes))
    for i in range(n):
        c_val = closes[i]
        t_val = timestamps[i]
        if c_val is None or t_val is None:
            continue
        p_num = safe_float(c_val, -1.0)
        t_num = int(safe_float(t_val, 0))
        if p_num > 0.0 and t_num > 0:
            series.append({"t": t_num * 1000, "p": round(p_num, 6)})

    price = safe_float(meta.get("regularMarketPrice"), 0.0)
    if price <= 0.0 and series:
        price = series[-1]["p"]
    if price <= 0.0:
        return None

    if not series:
        ts_meta = int(safe_float(meta.get("regularMarketTime"), time.time())) * 1000
        series = [{"t": ts_meta, "p": round(price, 6)}]
    else:
        series[-1]["p"] = round(price, 6)
        series = downsample_series(series, 120)

    chart_prev_close = safe_float(meta.get("chartPreviousClose"), 0.0)
    prev_close = safe_float(meta.get("previousClose"), 0.0)
    if prev_close <= 0.0:
        prev_close = chart_prev_close if chart_prev_close > 0.0 else series[0]["p"]

    if timeframe == "1D":
        ref_price = prev_close if prev_close > 0.0 else series[0]["p"]
    else:
        ref_price = chart_prev_close if chart_prev_close > 0.0 else series[0]["p"]

    change_abs = price - ref_price
    change_pct = (change_abs / ref_price) * 100.0 if ref_price > 0.0 else 0.0

    day_ref = prev_close if prev_close > 0.0 else ref_price
    day_change_abs = price - day_ref
    day_change_pct = (day_change_abs / day_ref) * 100.0 if day_ref > 0.0 else 0.0

    open_price = safe_float(meta.get("regularMarketOpen"), 0.0)
    if open_price <= 0.0:
        for o in opens:
            ov = safe_float(o, 0.0)
            if ov > 0.0:
                open_price = ov
                break
    if open_price <= 0.0:
        open_price = series[0]["p"]

    day_high = safe_float(meta.get("regularMarketDayHigh"), 0.0)
    if day_high <= 0.0:
        valid_h = [safe_float(h, 0.0) for h in highs if safe_float(h, 0.0) > 0.0]
        day_high = max(valid_h) if valid_h else max(pt["p"] for pt in series)

    day_low = safe_float(meta.get("regularMarketDayLow"), 0.0)
    if day_low <= 0.0:
        valid_l = [safe_float(l, 0.0) for l in lows if safe_float(l, 0.0) > 0.0]
        day_low = min(valid_l) if valid_l else min(pt["p"] for pt in series)

    volume = safe_float(meta.get("regularMarketVolume"), 0.0)
    if volume <= 0.0:
        volume = sum(safe_float(v, 0.0) for v in volumes if safe_float(v, 0.0) > 0.0)

    w52_high = safe_float(meta.get("fiftyTwoWeekHigh"), 0.0)
    w52_low = safe_float(meta.get("fiftyTwoWeekLow"), 0.0)

    name = str(
        meta.get("shortName") or meta.get("longName") or meta.get("symbol") or symbol
    ).strip()
    currency = str(meta.get("currency") or "USD").strip().upper()
    market_state = derive_market_state(meta)

    return {
        "symbol": str(meta.get("symbol") or symbol).strip().upper(),
        "requestedSymbol": symbol,
        "name": name,
        "currency": currency,
        "marketState": market_state,
        "price": round(price, 6),
        "prevClose": round(prev_close, 6),
        "referencePrice": round(ref_price, 6),
        "changeAbs": round(change_abs, 6),
        "changePct": round(change_pct, 4),
        "dayChangeAbs": round(day_change_abs, 6),
        "dayChangePct": round(day_change_pct, 4),
        "open": round(open_price, 6),
        "dayHigh": round(day_high, 6),
        "dayLow": round(day_low, 6),
        "volume": int(round(volume)),
        "fiftyTwoWeekHigh": round(w52_high, 6),
        "fiftyTwoWeekLow": round(w52_low, 6),
        "series": series,
    }


def run_stocks(symbols_csv, timeframe):
    symbols = parse_symbols(symbols_csv)
    tf = str(timeframe or "1D").strip().upper()
    if tf not in YAHOO_TF:
        tf = "1D"

    if not symbols:
        return {
            "status": "error",
            "error": "No stock symbols provided",
            "timeframe": tf,
            "updatedAtMs": now_ms(),
            "assets": [],
        }

    results_map = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=min(3, len(symbols))) as ex:
        fut_map = {ex.submit(fetch_one_stock, sym, tf): sym for sym in symbols}
        for fut in concurrent.futures.as_completed(fut_map):
            sym = fut_map[fut]
            try:
                res = fut.result()
                if res:
                    results_map[sym] = res
            except Exception:
                pass

    assets = [results_map[s] for s in symbols if s in results_map]
    return {
        "status": "ok" if assets else "error",
        "error": "" if assets else "Unable to fetch stock market data",
        "timeframe": tf,
        "updatedAtMs": now_ms(),
        "assets": assets,
    }


def main():
    if len(sys.argv) < 3:
        print(
            json.dumps(
                {
                    "status": "error",
                    "error": "Usage: market_data.py <crypto|stocks> <SYMBOLS_CSV> [TIMEFRAME] [CURRENCY]",
                    "updatedAtMs": now_ms(),
                    "assets": [],
                }
            )
        )
        return 1

    mode = sys.argv[1].strip().lower()
    symbols_csv = sys.argv[2]
    timeframe = sys.argv[3] if len(sys.argv) > 3 else "1D"

    if mode == "crypto":
        currency = sys.argv[4] if len(sys.argv) > 4 else "USD"
        out = run_crypto(symbols_csv, timeframe, currency)
    elif mode == "stocks":
        out = run_stocks(symbols_csv, timeframe)
    else:
        out = {
            "status": "error",
            "error": f"Unknown mode: {mode}",
            "updatedAtMs": now_ms(),
            "assets": [],
        }

    print(json.dumps(out, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
