import express from "express";
import cors from "cors";

const app = express();
app.use(cors());

const COMPANIES = {
  AAPL:  { name: "Apple"    },
  TSLA:  { name: "Tesla"    },
  NKE:   { name: "Nike"     },
  NFLX:  { name: "Netflix"  },
  GOOGL: { name: "Google"   },
  META:  { name: "Meta"     },
  SPOT:  { name: "Spotify"  },
  DIS:   { name: "Disney"   },
  GME:   { name: "GameStop" },
  AMZN:  { name: "Amazon"   },
};

async function fetchStock(ticker) {
  const url = `https://query1.finance.yahoo.com/v8/finance/chart/${ticker}?interval=1d&range=1d`;
  const res = await fetch(url, {
    headers: {
      "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36",
    },
  });
  if (!res.ok) throw new Error(`HTTP ${res.status} for ${ticker}`);
  const json = await res.json();
  const meta = json?.chart?.result?.[0]?.meta;
  if (!meta) throw new Error(`No data in response for ${ticker}`);

  const price     = meta.regularMarketPrice ?? 0;
  const prevClose = meta.chartPreviousClose ?? meta.previousClose ?? price;
  const change    = price - prevClose;
  const changePct = prevClose > 0 ? (change / prevClose) * 100 : 0;

  return {
    name:          COMPANIES[ticker].name,
    price:         Math.round(price * 100) / 100,
    change:        Math.round(change * 100) / 100,
    changePct:     Math.round(changePct * 100) / 100,
    high:          Math.round((meta.regularMarketDayHigh ?? price) * 100) / 100,
    low:           Math.round((meta.regularMarketDayLow  ?? price) * 100) / 100,
    buildingHeight: normaliseHeight(changePct),
    events:        getEvents(changePct),
  };
}

let cache = null;
let lastFetch = 0;
const CACHE_TTL = 30_000;

async function fetchAllStocks() {
  const now = Date.now();
  if (cache && now - lastFetch < CACHE_TTL) {
    console.log("📦 Serving from cache");
    return cache;
  }
  console.log("📡 Fetching fresh data from Yahoo Finance...");
  const results = {};
  for (const ticker of Object.keys(COMPANIES)) {
    try {
      results[ticker] = await fetchStock(ticker);
      console.log(`  ✅ ${ticker}: $${results[ticker].price} (${results[ticker].changePct}%)`);
    } catch (err) {
      console.error(`  ❌ ${ticker} failed:`, err.message);
      if (cache?.[ticker]) results[ticker] = cache[ticker];
    }
  }
  cache = results;
  lastFetch = now;
  return results;
}

function normaliseHeight(changePct) {
  const clamped    = Math.max(-10, Math.min(10, changePct));
  const normalised = (clamped + 10) / 20;
  return Math.round(5 + normalised * 75);
}

function getEvents(changePct) {
  const events = [];
  if (changePct <= -5) events.push("EARTHQUAKE");
  if (changePct <= -3) events.push("FIRE");
  if (changePct <= -1) events.push("STORM");
  if (changePct >= 3)  events.push("GOLDEN_GLOW");
  if (changePct >= 1)  events.push("CONFETTI");
  return events;
}

app.get("/market", async (req, res) => {
  try {
    const data = await fetchAllStocks();
    res.json({ ok: true, timestamp: Date.now(), data });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

app.get("/health", (req, res) => {
  res.json({ ok: true, uptime: process.uptime() });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, async () => {
  console.log(`\n🏙️  Market City server on port ${PORT}`);
  console.log(`🧪  Testing connection to Yahoo Finance...`);
  try {
    const test = await fetchStock("AAPL");
    console.log(`✅  Connection works! AAPL = $${test.price}\n`);
  } catch (err) {
    console.error(`❌  Connection test failed:`, err.message);
    console.error(`    Make sure you have internet access.\n`);
  }
});

// Keep Render free tier awake by self-pinging every 10 minutes
const SELF_URL = process.env.RENDER_EXTERNAL_URL;
if (SELF_URL) {
  setInterval(async () => {
    try {
      await fetch(`${SELF_URL}/health`);
      console.log("🔁 Self-ping sent to stay awake");
    } catch (e) {
      console.warn("⚠️  Self-ping failed:", e.message);
    }
  }, 10 * 60 * 1000); // every 10 minutes
}
