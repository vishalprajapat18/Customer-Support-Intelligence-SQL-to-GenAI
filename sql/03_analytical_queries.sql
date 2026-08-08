-- ============================================================
-- 15 ANALYTICAL QUERIES — Customer Support Operations
-- Written for SQL Server Management Studio (T-SQL)
--
-- Schema (built from a flat CSV — see setup script):
--   customers(customer_id, email, name, age, gender)
--   products(product_id, product_name, category)
--   ticket_subjects(subject_id, subject_name)
--   tickets(ticket_id, customer_id, product_id, subject_id,
--           ticket_type, description, status, resolution,
--           priority, channel, purchase_date,
--           first_response_time, time_to_resolution,
--           satisfaction_rating)
-- ============================================================


-- ────────────────────────────────────────────────────────────
-- Q1: OVERALL TICKET HEALTH
-- The starting point for any ops review — what share of 
-- tickets is actually getting resolved?
-- ────────────────────────────────────────────────────────────

SELECT
    status,
    COUNT(*) AS tickets,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS pct_of_total
FROM tickets
GROUP BY status
ORDER BY tickets DESC;


-- ────────────────────────────────────────────────────────────
-- Q2: BACKLOG BY TICKET TYPE — WITH RANK
-- Which ticket types have the worst resolution rates?
-- DENSE_RANK here because if two types tie, we still want
-- the next one numbered consecutively (no gaps).
-- ────────────────────────────────────────────────────────────

SELECT
    ticket_type,
    COUNT(*) AS total,
    SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) AS unresolved,
    ROUND(100.0 * SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate,
    DENSE_RANK() OVER (
        ORDER BY ROUND(100.0 * SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) DESC
    ) AS worst_rank
FROM tickets
GROUP BY ticket_type;


-- ────────────────────────────────────────────────────────────
-- Q3: BACKLOG CONCENTRATION — TYPE × PRIORITY
-- Which combinations are bleeding the most? We use RANK here
-- and also a running total of unresolved tickets so you can 
-- see how quickly the top combos accumulate the backlog.
-- "The top 5 combos own X% of all unresolved tickets."
-- ────────────────────────────────────────────────────────────

WITH combo_stats AS (
    SELECT
        ticket_type,
        priority,
        COUNT(*) AS total,
        SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) AS unresolved
    FROM tickets
    GROUP BY ticket_type, priority
)
SELECT TOP 10
    ticket_type,
    priority,
    total,
    unresolved,
    ROUND(100.0 * unresolved / total, 1) AS unresolved_rate,
    RANK() OVER (ORDER BY unresolved DESC) AS volume_rank,
    -- running total: as you go down this list, how much of the 
    -- backlog have you accounted for?
    SUM(unresolved) OVER (ORDER BY unresolved DESC) AS running_unresolved,
    ROUND(100.0 * SUM(unresolved) OVER (ORDER BY unresolved DESC)
        / SUM(unresolved) OVER (), 1) AS running_pct_of_backlog
FROM combo_stats
ORDER BY unresolved DESC;


-- ────────────────────────────────────────────────────────────
-- Q4: PRODUCT CATEGORY RISK — RANKED + CUMULATIVE
-- Which product categories are responsible for the most 
-- unresolved tickets? Running sum shows how many categories
-- you need to fix to cover 50%, 75% of the problem.
-- ────────────────────────────────────────────────────────────

SELECT
    p.category,
    COUNT(*) AS total_tickets,
    SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) AS unresolved,
    ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate,
    ROUND(AVG(CASE WHEN t.status = 'Closed' THEN t.satisfaction_rating END), 2) AS avg_csat,
    ROW_NUMBER() OVER (
        ORDER BY SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) DESC
    ) AS rank_by_volume,
    SUM(SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END)) OVER (
        ORDER BY SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) DESC
    ) AS cumulative_unresolved
FROM tickets t
INNER JOIN products p ON t.product_id = p.product_id
GROUP BY p.category;


-- ────────────────────────────────────────────────────────────
-- Q5: CHANNEL EFFECTIVENESS — WITH RANK PER METRIC
-- Ranking channels separately by unresolved rate and by CSAT.
-- If a channel ranks #1 on unresolved rate but #4 on CSAT,
-- that's a disconnect worth investigating.
-- ────────────────────────────────────────────────────────────

SELECT
    channel,
    COUNT(*) AS total,
    SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) AS unresolved,
    ROUND(100.0 * SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate,
    RANK() OVER (
        ORDER BY ROUND(100.0 * SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) DESC
    ) AS rank_by_unresolved,
    ROUND(AVG(CASE WHEN status = 'Closed' THEN satisfaction_rating END), 2) AS avg_csat,
    RANK() OVER (
        ORDER BY AVG(CASE WHEN status = 'Closed' THEN satisfaction_rating END) ASC
    ) AS rank_by_worst_csat
FROM tickets
GROUP BY channel;


-- ────────────────────────────────────────────────────────────
-- Q6: SATISFACTION BREAKDOWN BY PRIORITY
-- Among resolved tickets, how do outcomes differ by priority?
-- LAG lets us compare each priority level to the one above it —
-- "Critical is X points worse than High."
-- ────────────────────────────────────────────────────────────

WITH priority_stats AS (
    SELECT
        priority,
        COUNT(*) AS resolved_tickets,
        ROUND(AVG(satisfaction_rating), 2) AS avg_csat,
        SUM(CASE WHEN satisfaction_rating <= 2 THEN 1 ELSE 0 END) AS poor_outcomes,
        ROUND(100.0 * SUM(CASE WHEN satisfaction_rating <= 2 THEN 1 ELSE 0 END) / COUNT(*), 1) AS poor_rate
    FROM tickets
    WHERE status = 'Closed'
    GROUP BY priority
)
SELECT
    priority,
    resolved_tickets,
    avg_csat,
    -- how does this priority's CSAT compare to the previous row?
    LAG(avg_csat) OVER (ORDER BY poor_rate) AS prev_csat,
    avg_csat - LAG(avg_csat) OVER (ORDER BY poor_rate) AS csat_diff_from_prev,
    poor_outcomes,
    poor_rate
FROM priority_stats
ORDER BY poor_rate;


-- ────────────────────────────────────────────────────────────
-- Q7: WAR ROOM LIST — WORST MICRO-SEGMENTS
-- Cross type × channel × priority, rank by poor-outcome rate.
-- ROW_NUMBER gives each segment a clean rank (no ties).
-- This is the list you tape to the wall in an ops war room.
-- ────────────────────────────────────────────────────────────

WITH segment_stats AS (
    SELECT
        ticket_type,
        channel,
        priority,
        COUNT(*) AS n,
        ROUND(AVG(satisfaction_rating), 2) AS avg_csat,
        SUM(CASE WHEN satisfaction_rating <= 2 THEN 1 ELSE 0 END) AS poor_outcomes,
        ROUND(100.0 * SUM(CASE WHEN satisfaction_rating <= 2 THEN 1 ELSE 0 END) / COUNT(*), 1) AS poor_rate
    FROM tickets
    WHERE status = 'Closed'
    GROUP BY ticket_type, channel, priority
    HAVING COUNT(*) >= 10
)
SELECT TOP 10
    ROW_NUMBER() OVER (ORDER BY poor_rate DESC) AS risk_rank,
    ticket_type,
    channel,
    priority,
    n,
    avg_csat,
    poor_outcomes,
    poor_rate
FROM segment_stats
ORDER BY poor_rate DESC;


-- ────────────────────────────────────────────────────────────
-- Q8: PRODUCTS RANKED WITHIN THEIR CATEGORY
-- Instead of one global ranking, rank products against their 
-- peers in the same category. A product might look fine 
-- globally but be the worst in its category.
-- ────────────────────────────────────────────────────────────

WITH product_stats AS (
    SELECT
        p.product_name,
        p.category,
        COUNT(*) AS total_tickets,
        SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) AS unresolved,
        ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate
    FROM tickets t
    INNER JOIN products p ON t.product_id = p.product_id
    GROUP BY p.product_name, p.category
)
SELECT
    product_name,
    category,
    total_tickets,
    unresolved,
    unresolved_rate,
    -- rank within its own category
    RANK() OVER (PARTITION BY category ORDER BY unresolved_rate DESC) AS rank_in_category,
    -- also rank globally for comparison
    DENSE_RANK() OVER (ORDER BY unresolved_rate DESC) AS global_rank
FROM product_stats
ORDER BY category, rank_in_category;


-- ────────────────────────────────────────────────────────────
-- Q9: TICKET SUBJECTS — RANKED + RUNNING TOTAL
-- Which issue types have the worst resolution rates? Running
-- sum tells the ops manager: "if we fix playbooks for the top 
-- 5 subjects, we cover X unresolved tickets."
-- ────────────────────────────────────────────────────────────

SELECT
    ts.subject_name,
    COUNT(*) AS total,
    SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) AS unresolved,
    ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate,
    ROUND(AVG(CASE WHEN t.status = 'Closed' THEN t.satisfaction_rating END), 2) AS avg_csat,
    ROW_NUMBER() OVER (
        ORDER BY SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) DESC
    ) AS subject_rank,
    SUM(SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END)) OVER (
        ORDER BY SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) DESC
    ) AS running_unresolved
FROM tickets t
INNER JOIN ticket_subjects ts ON t.subject_id = ts.subject_id
GROUP BY ts.subject_name;


-- ────────────────────────────────────────────────────────────
-- Q10: PRIORITY × TYPE — TRIAGE REALITY CHECK
-- If priority assignment is meaningful, you'd see Technical 
-- Issues skewing Critical and Product Recommendations skewing
-- Low. Perfectly flat ~25% across the board = random tagging,
-- which means the priority field carries little real signal.
-- ────────────────────────────────────────────────────────────

SELECT
    ticket_type,
    ROUND(100.0 * SUM(CASE WHEN priority = 'Critical' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_critical,
    ROUND(100.0 * SUM(CASE WHEN priority = 'High' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_high,
    ROUND(100.0 * SUM(CASE WHEN priority = 'Medium' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_medium,
    ROUND(100.0 * SUM(CASE WHEN priority = 'Low' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_low,
    COUNT(*) AS total
FROM tickets
GROUP BY ticket_type
ORDER BY ticket_type;


-- ────────────────────────────────────────────────────────────
-- Q11: REPEAT CUSTOMERS — LOYAL OR NEGLECTED?
-- Customers with 2+ tickets. Do their outcomes get worse the
-- more tickets they file? That's a retention red flag.
-- ────────────────────────────────────────────────────────────

WITH customer_history AS (
    SELECT
        t.customer_id,
        c.name,
        COUNT(*) AS ticket_count,
        SUM(CASE WHEN t.status = 'Closed' THEN 1 ELSE 0 END) AS resolved,
        SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) AS still_open,
        ROUND(AVG(CASE WHEN t.status = 'Closed' THEN t.satisfaction_rating END), 2) AS avg_csat
    FROM tickets t
    INNER JOIN customers c ON t.customer_id = c.customer_id
    GROUP BY t.customer_id, c.name
    HAVING COUNT(*) > 1
)
SELECT
    ticket_count,
    COUNT(*) AS num_customers,
    ROUND(AVG(avg_csat), 2) AS avg_csat,
    SUM(still_open) AS total_unresolved
FROM customer_history
GROUP BY ticket_count
ORDER BY ticket_count;


-- ────────────────────────────────────────────────────────────
-- Q12: AGE GROUP ANALYSIS — NTILE QUARTILES
-- Instead of hardcoded age bands, use NTILE to split customers
-- into 4 equal-sized groups by age. Cleaner and adapts to any
-- age distribution automatically.
-- ────────────────────────────────────────────────────────────

WITH age_quartiles AS (
    SELECT
        t.ticket_id,
        t.status,
        t.satisfaction_rating,
        c.age,
        NTILE(4) OVER (ORDER BY c.age) AS age_quartile
    FROM tickets t
    INNER JOIN customers c ON t.customer_id = c.customer_id
)
SELECT
    age_quartile,
    MIN(age) AS age_from,
    MAX(age) AS age_to,
    COUNT(*) AS total_tickets,
    SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) AS unresolved,
    ROUND(100.0 * SUM(CASE WHEN status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate,
    ROUND(AVG(CASE WHEN status = 'Closed' THEN satisfaction_rating END), 2) AS avg_csat
FROM age_quartiles
GROUP BY age_quartile
ORDER BY age_quartile;


-- ────────────────────────────────────────────────────────────
-- Q13: CHANNEL × CATEGORY — BEST & WORST CHANNEL PER CATEGORY
-- For each product category, which channel has the highest and 
-- lowest unresolved rate? Uses FIRST_VALUE and LAST_VALUE 
-- to pull the best and worst channels in one pass.
-- ────────────────────────────────────────────────────────────

WITH channel_cat AS (
    SELECT
        p.category,
        t.channel,
        COUNT(*) AS tickets,
        ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS unresolved_rate,
        ROW_NUMBER() OVER (PARTITION BY p.category ORDER BY 
            ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) DESC
        ) AS worst_rank,
        ROW_NUMBER() OVER (PARTITION BY p.category ORDER BY 
            ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) ASC
        ) AS best_rank
    FROM tickets t
    INNER JOIN products p ON t.product_id = p.product_id
    GROUP BY p.category, t.channel
    HAVING COUNT(*) >= 20
)
SELECT
    category,
    channel,
    unresolved_rate,
    CASE WHEN worst_rank = 1 THEN 'WORST' WHEN best_rank = 1 THEN 'BEST' ELSE '' END AS flag
FROM channel_cat
WHERE worst_rank = 1 OR best_rank = 1
ORDER BY category, unresolved_rate DESC;


-- ────────────────────────────────────────────────────────────
-- Q14: SATISFACTION DISTRIBUTION + CUMULATIVE %
-- Shows the shape of ratings with a running percentage.
-- If 40% of all ratings are 1 or 2, that's a very different 
-- story than a smooth bell curve.
-- ────────────────────────────────────────────────────────────

SELECT
    satisfaction_rating AS rating,
    COUNT(*) AS ticket_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS pct,
    SUM(COUNT(*)) OVER (ORDER BY satisfaction_rating) AS cumulative_tickets,
    ROUND(100.0 * SUM(COUNT(*)) OVER (ORDER BY satisfaction_rating)
        / SUM(COUNT(*)) OVER(), 1) AS cumulative_pct
FROM tickets
WHERE status = 'Closed' AND satisfaction_rating IS NOT NULL
GROUP BY satisfaction_rating
ORDER BY satisfaction_rating;


-- ────────────────────────────────────────────────────────────
-- Q15: UNRESOLVED TICKETS — RISK TRIAGE QUEUE
-- Joins all 4 tables. Assigns a risk tier based on priority
-- and category-level unresolved rate. Uses PERCENT_RANK to
-- show where each ticket sits relative to the full backlog.
-- This is the SQL-based triage queue that ML will replace.
-- ────────────────────────────────────────────────────────────

WITH category_risk AS (
    SELECT
        p.category,
        ROUND(100.0 * SUM(CASE WHEN t.status != 'Closed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cat_unresolved_rate
    FROM tickets t
    INNER JOIN products p ON t.product_id = p.product_id
    GROUP BY p.category
)
SELECT TOP 20
    t.ticket_id,
    c.name AS customer_name,
    p.product_name,
    p.category,
    ts.subject_name,
    t.priority,
    t.channel,
    cr.cat_unresolved_rate,
    CASE 
        WHEN t.priority IN ('Critical','High') AND cr.cat_unresolved_rate > 67 THEN 'HIGH RISK'
        WHEN t.priority IN ('Critical','High') OR cr.cat_unresolved_rate > 67 THEN 'MEDIUM RISK'
        ELSE 'STANDARD'
    END AS risk_tier,
    -- where does this ticket's category risk sit among all categories?
    ROUND(PERCENT_RANK() OVER (ORDER BY cr.cat_unresolved_rate) * 100, 0) AS category_risk_percentile
FROM tickets t
INNER JOIN customers c ON t.customer_id = c.customer_id
INNER JOIN products p ON t.product_id = p.product_id
INNER JOIN ticket_subjects ts ON t.subject_id = ts.subject_id
INNER JOIN category_risk cr ON p.category = cr.category
WHERE t.status != 'Closed'
ORDER BY
    CASE WHEN t.priority IN ('Critical','High') AND cr.cat_unresolved_rate > 67 THEN 1
         WHEN t.priority IN ('Critical','High') OR cr.cat_unresolved_rate > 67 THEN 2
         ELSE 3 END,
    cr.cat_unresolved_rate DESC;

