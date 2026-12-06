# YCoding

OpenUsage reads token usage metrics from YCoding's local SQLite database (`ycoding.db`) and folds
them into each matching native provider card (**Claude**, **Codex**, **Antigravity**, and
**Cursor**). OpenUsage does not pull quotas from YCoding; each provider card connects directly to
its upstream provider using available OAuth or API-key credentials.

## Direct Provider Connections

When a native login or API key is missing or expired, OpenUsage can fall back read-only to the
active credential stored in `ycoding.db` for **Claude**, **Codex**, **Cursor**,
**OpenRouter**, and **Z.ai**. OpenUsage never writes credentials back to `ycoding.db`.

## Token Usage Metrics

YCoding request records (`session_provider_request`) are aggregated by local day and model and
merged into each matching provider's **Today**, **Yesterday**, **Last 30 Days**, **Usage Trend**,
and the dashboard **Total Spend** chart. Recorded costs are preserved when present, and unpriced
requests are estimated through OpenUsage's shared model-pricing catalog.

When multiple Claude accounts are configured, YCoding Claude usage is attributed to each card by
its recorded session binding or profile directory.

YCoding integration is separate from **Settings → Profiles**, which configures additional Claude
and Codex folders on disk.
