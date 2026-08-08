-- ============================================================
-- Basic EDA queries (Q0.1 - Q0.5)
-- Profiling queries to establish the size and shape of the
-- data before the deeper analysis. Basic aggregation, CTEs,
-- and subqueries.
--
-- Schema:
--   customers(customer_id, email, name, age, gender)
--   products(product_id, product_name, category)
--   ticket_subjects(subject_id, subject_name)
--   tickets(ticket_id, customer_id, product_id, subject_id,
--           ticket_type, status, priority, channel,
--           satisfaction_rating, ...)
-- ============================================================


-- ────────────────────────────────────────────────────────────
-- Q0.1: HOW BIG IS THE DATASET?
-- The very first thing to check — how many tickets, customers,
-- and products are we working with? Simple counts, but every
-- analysis should start by stating the scale of the data.
-- ────────────────────────────────────────────────────────────

SELECT
    (SELECT COUNT(*) FROM tickets)         AS total_tickets,
    (SELECT COUNT(*) FROM customers)       AS total_customers,
    (SELECT COUNT(*) FROM products)        AS total_products,
    (SELECT COUNT(*) FROM ticket_subjects) AS total_subjects;


-- ────────────────────────────────────────────────────────────
-- Q0.2: TICKET VOLUME BY TYPE
-- What kinds of tickets do we get most? A basic GROUP BY count.
-- This is the first chart in any support dashboard — the mix
-- of what customers are actually contacting us about.
-- ────────────────────────────────────────────────────────────

SELECT
    ticket_type,
    COUNT(*) AS ticket_count
FROM tickets
GROUP BY ticket_type
ORDER BY ticket_count DESC;


-- ────────────────────────────────────────────────────────────
-- Q0.3: HOW MANY TICKETS HAVE A SATISFACTION SCORE?
-- Satisfaction is only recorded for closed tickets. Before we
-- analyze CSAT, we should know how much of the data even has it.
-- This is a data-completeness check — important to state up
-- front so nobody thinks the CSAT analysis covers all tickets.
-- ────────────────────────────────────────────────────────────

SELECT
    COUNT(*) AS total_tickets,
    COUNT(satisfaction_rating) AS tickets_with_csat,
    COUNT(*) - COUNT(satisfaction_rating) AS missing_csat,
    ROUND(100.0 * COUNT(satisfaction_rating) / COUNT(*), 1) AS pct_with_csat
FROM tickets;


-- ────────────────────────────────────────────────────────────
-- Q0.4: AVERAGE CUSTOMER AGE BY GENDER
-- A quick demographic sanity check using a simple JOIN between
-- tickets and customers. Confirms the customer base is balanced
-- and the age data looks reasonable (no negative ages, etc).
-- ────────────────────────────────────────────────────────────

SELECT
    c.gender,
    COUNT(DISTINCT c.customer_id) AS customers,
    ROUND(AVG(c.age), 1) AS avg_age,
    MIN(c.age) AS youngest,
    MAX(c.age) AS oldest
FROM customers c
GROUP BY c.gender
ORDER BY customers DESC;


-- ────────────────────────────────────────────────────────────
-- Q0.5: WHICH PRODUCT CATEGORIES GET THE MOST TICKETS?
-- A CTE first counts tickets per category, then the outer
-- query expresses each category as a share of the total.
-- ────────────────────────────────────────────────────────────

WITH category_counts AS (
    SELECT
        p.category,
        COUNT(*) AS ticket_count
    FROM tickets t
    INNER JOIN products p ON t.product_id = p.product_id
    GROUP BY p.category
)
SELECT
    category,
    ticket_count,
    ROUND(100.0 * ticket_count / (SELECT SUM(ticket_count) FROM category_counts), 1) AS pct_of_all_tickets
FROM category_counts
ORDER BY ticket_count DESC;

