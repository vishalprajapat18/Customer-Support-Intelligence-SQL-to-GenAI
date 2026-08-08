# Customer Support Intelligence: SQL to GenAI

**A full-stack analytics project: SQL → Python → Explainable ML → GenAI, built on a customer support ticket dataset.**

> Analyzing 8,469 customer support tickets to find where the backlog concentrates, what drives poor customer outcomes, and how an AI triage layer could catch what manual tagging misses.

---

## The Business Problem

A support operations team is drowning in tickets. Two-thirds of them sit unresolved. The team needs to know three things:

1. **Where is the backlog concentrated?** Which ticket types, priorities, products, and channels are disproportionately stuck — so limited staff can be pointed at the right places.
2. **What actually drives poor customer satisfaction?** Among resolved tickets, is it priority, channel, product, or something less obvious?
3. **Does human-assigned priority reflect real urgency?** If not, there's a case for an AI-assisted triage layer that reads the actual ticket text.

This project answers all three, and mirrors what real support/ops teams are building right now — deliberately different from generic churn/RFM portfolio projects.

---

## Dataset

- **Source:** [Customer Support Ticket Dataset — Kaggle](https://www.kaggle.com/datasets/suraj520/customer-support-ticket-dataset)
- **Size:** 8,469 tickets, 17 raw columns
- **Grain:** one row per support ticket
- **Note on data quality:** This is a synthetic dataset. Two findings shaped the project design:
  - The `First Response Time` and `Time to Resolution` fields are **not sequentially valid** — 49% of closed tickets show resolution occurring *before* first response. So there is no usable resolution-duration or true "SLA breach" signal. The project uses honest, computable targets instead: **unresolved risk** (ticket stuck Open/Pending) and **poor outcome** (satisfaction ≤ 2).
  - Human-assigned `Priority` is distributed almost perfectly uniformly across every ticket type (~25% each) — functionally random. This is itself a finding, and motivates the AI triage angle.

---

## Tech Stack & Why Each Tool

| Stage | Tool | Why |
|-------|------|-----|
| **Database + SQL** | SQL Server (T-SQL) | Normalize the flat CSV into a real relational schema; run windowed aggregation the way it's done in production |
| **EDA + Viz** | Python (pandas, matplotlib/seaborn) | Distribution analysis and visual storytelling that SQL can't show |
| **Risk Prediction Model** | scikit-learn + SHAP | Predict unresolved/poor-outcome risk, then use SHAP so the business can see *why* a ticket is flagged |
| **GenAI** | LLM prompting | Auto-classify sentiment/urgency from ticket text and summarize threads — the AI triage layer |

The stack **progresses deliberately**: SQL answers "what happened and where," Python shows "what the distributions look like," ML explains "what drives risk," and GenAI demonstrates "how to act on unstructured text at scale." Each stage does what the previous one couldn't.

---

## Repository Structure

\`\`\`
.
├── data/
│   └── customer_support_tickets.csv     # raw dataset (Kaggle)
├── sql/
│   ├── 01_setup_normalize.sql           # flat CSV → 4 normalized tables
│   ├── 02_warmup_eda.sql                # 5 basic EDA queries
│   └── 03_analytical_queries.sql        # 15 analytical queries (CTEs, window functions)
└── README.md
\`\`\`

*(Python, ML, and GenAI folders added in later phases.)*

---

## Phase 1 — Database Design & SQL (complete)

### Normalization

The raw data is a single flat CSV — the way a CRM export actually arrives. I normalized it into **four tables**:

- **`customers`** — one row per unique email (demographics)
- **`products`** — one row per product, with a `category` I inferred from product names (ops teams staff by product line, not SKU)
- **`ticket_subjects`** — 16 controlled values → lookup table
- **`tickets`** — the fact table, with foreign keys (`customer_id`, `product_id`, `subject_id`) to the three dimensions

**Why IDs instead of repeated text:** integer foreign keys join faster and mean a product rename touches one row, not thousands. This is the core normalization argument.

### The SQL

- **`02_warmup_eda.sql`** — dataset size, ticket mix, CSAT completeness, demographic checks. Basic CTEs and subqueries.
- **`03_analytical_queries.sql`** — 15 queries using `RANK`, `DENSE_RANK`, `ROW_NUMBER`, `LAG`, `NTILE`, `PERCENT_RANK`, running sums, and `PARTITION BY` — each with a comment explaining the business question it answers.

### Key Phase 1 findings

- **67% of tickets are unresolved** — a systemic backlog, not one bad segment.
- **Backlog is spread, not concentrated** — the worst 10 type×priority combos each own only ~5% of the pile, so there's no single quick fix.
- **Priority assignment is functionally random** — every ticket type is ~25% Critical / High / Medium / Low. Strong motivation for AI-assisted triage.
- **The worst micro-segments are specific** — e.g. Phone + Refund + High priority hits a 61% poor-outcome rate vs. 40% overall.

---

## How to Run

1. Import \`data/customer_support_tickets.csv\` into SQL Server via **Import Flat File** → table name \`raw_tickets\`.
2. Run \`sql/01_setup_normalize.sql\` — builds and populates the 4 tables. The verification block confirms \`tickets\` = 8,469 rows.
3. Run \`sql/02_warmup_eda.sql\` and \`sql/03_analytical_queries.sql\`.

---

## Roadmap

- [x] **Phase 1** — Database design + SQL
- [ ] **Phase 2** — Python EDA & visualization
- [ ] **Phase 3** — Risk Prediction Model (predict at-risk tickets, interpreted with SHAP)
- [ ] **Phase 4** — GenAI triage layer (sentiment/urgency classification, thread summarization)
- [ ] **Phase 5** — Case study write-up

---

## Limitations (honest notes)

- The dataset is **synthetic**; real support data would show spikier, more informative distributions. The analytical *methods* are what transfer.
- No agent-level data exists, so agent performance analysis isn't possible — a real version of this project would include it.
- The timestamp fields don't support true SLA/duration analysis (documented above); the project adapts by using status- and satisfaction-based targets.
