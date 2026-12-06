# Antigravity

Tracks pool quotas for Antigravity (Google's AI IDE) from the `agy` CLI's usage report, `agy usage --json`.

Antigravity connections configured in YCoding appear as separate [YCoding profile cards](../ycoding.md).
Those cards use the usage YCoding reports for each connection; the native app and `agy` sources below
continue to belong to the native Antigravity provider.

## What it tracks

Antigravity has two shared quota pools, and each pool has two windows — a rolling 5-hour window and a weekly window:

| Metric | Meaning |
|---|---|
| Session | The shared Gemini pool (Pro and Flash draw from the same quota), rolling 5-hour window |
| Weekly | The same Gemini pool's weekly window |
| Claude | The shared non-Gemini pool (Claude, GPT-OSS, …), rolling 5-hour window |
| Claude Weekly | The same non-Gemini pool's weekly window |
| Argon Weekly | The separate weekly-only Gemini 4 Argon quota that paid Pro plans get |
| Usage Trend | Daily token usage from local Antigravity conversations |
| Today / Yesterday / Last 30 Days | Local token usage and estimated API-equivalent spend |

Gemini Pro and Gemini Flash are one pool: using either model drains the same quota, so OpenUsage shows one meter per window instead of separate Pro and Flash meters. That pair is named Session and Weekly to match the other providers' rows. Every non-Gemini model shares the second pool, shown under the Claude name. The quota API reports fractions, while token usage and estimated spend come separately from local conversation databases.

Observed quota-summary payloads report a dedicated weekly-only Argon allowance for paid Pro plans, with no five-hour Argon bucket. Their description says Ultra includes Argon in the larger Gemini pool. OpenUsage shows Argon Weekly only when the exact observed bucket is present with a usable remaining fraction; it never infers an allowance from the plan name. An absent bucket reads **No data**, not zero. The row is enabled, On Demand, and unpinned by default, after Claude Weekly and before Usage Trend.

While a pool's rolling 5-hour window has no usage yet, that meter reads **Not started** on the trailing label instead of a reset countdown; hover explains that the session begins after your first message. The weekly meters always show a normal reset countdown.

## Where usage comes from

OpenUsage runs `agy usage --json`, the same quota report the `agy` CLI prints. The CLI holds your sign-in, so OpenUsage never reads Antigravity's credentials or Keychain items. The report doesn't include a plan name, so none is shown.

If `agy` is not installed or not signed in you'll see *Start Antigravity or run `agy` and try again.*

## Spend and usage history

OpenUsage reads generation token counts, including the fixed system prompt, from every `~/.gemini/antigravity*/conversations` store (the `agy` CLI, the Antigravity IDE, the Antigravity 2.0 app, and ACP sessions) and estimates their API-equivalent cost using the shared [model pricing](../pricing.md). Today, Yesterday, and Last 30 Days contribute to the Total Spend card alongside the other providers. These are estimates, not charges from your Antigravity subscription, and conversation data never leaves your Mac. Previously scanned conversations are reused on refresh, so only new generation records need to be read.

When the model picker is on its default, Antigravity logs a placeholder ID (`gemini-default`, `gemini-pro-default`) and records the model that actually served the turn as a display label such as "Gemini 3.1 Pro (High)". OpenUsage prices those turns by that label, falling back to the placeholder ID when the label has no known rate (`gemini-pro-default` prices as Gemini 3.1 Pro). Anything that still cannot be priced remains visible in the unknown-models warning.

The model breakdown groups by model family: effort variants such as `gemini-3.1-pro-low`, display labels, and placeholder IDs all count under one `gemini-3.1-pro` row, since they bill at the same rate. Names OpenUsage cannot map keep their raw text. Prompt-context records that carry no model and no generated tokens are not generations and are ignored.

Subagents that Antigravity launches with a model tier (`flash_lite`, `flash`, `pro`) are logged with a `-tiered` model ID, such as `gemini-3.7-flash-tiered`. That is the same model at the same rate, so it counts under the base model's row.

The transcript logs don't include token accounting, so they aren't used. Missing or unpriced models aren't assigned an invented price, and unusually large generation records are skipped with a warning to keep memory usage bounded.

## Troubleshooting

- **"Start Antigravity or run `agy`…"** — sign in to the Antigravity app (or run `agy`) so a usable token exists, then refresh.
- **"Antigravity usage is temporarily unavailable…"** — `agy usage` failed or timed out. Run `agy usage` in a terminal to see its error, then refresh.
- **A meter shows "No data"** — that pool/window wasn't in the latest response (some tiers only report certain windows). The other meters still update.
- **Argon Weekly shows "No data"** — `agy usage` did not report the `gemini-argon-wtu-weekly` bucket for your account.
- **Spend or usage history shows "No data"** — Antigravity hasn't written usable conversation databases yet. Run an Antigravity or `agy` session, then refresh.
- **Where did the Gemini Pro and Flash meters go?** — merged: both models draw from the one shared Gemini pool, which is now the single Session meter.
- **Quotas look full after heavy use** — the 5-hour windows reset on a rolling basis and the weekly windows once a week; the reset time is shown on each meter.

## Under the hood

Quota comes from `agy usage --json`. It reports two groups: Gemini Models (`gemini-5h` and `gemini-weekly`) and Claude and GPT models (`3p-5h` and `3p-weekly`). OpenUsage matches buckets by exact ID; the Argon bucket (`gemini-argon-wtu-weekly`) is matched the same way. Spend history comes from the generation-accounting protobuf records in each local conversation database.

Thanks to [FelixIsaac](https://github.com/FelixIsaac) for identifying the conversation-database source and contributing the original SQLite/protobuf implementation in [issue #1120](https://github.com/robinebers/openusage/issues/1120) and [pull request #1058](https://github.com/robinebers/openusage/pull/1058).

> Reverse-engineered from the app and language-server binary; endpoints and storage may change without notice.

## Argon Source Evidence

The exact `gemini-argon-wtu-weekly` bucket and its Pro/Ultra description come from public provider-payload
captures in [OpenUsage issue #1397](https://github.com/robinebers/openusage/issues/1397) and
[OmniRoute pull request #18026](https://github.com/cheaper-inference/OmniRoute/pull/18026), not a published
Google bucket schema. Google's [statusline documentation](https://www.antigravity.google/docs/cli/statusline)
documents quota buckets but does not enumerate this ID. Unverified aliases and five-hour Argon IDs are
not recognized.
