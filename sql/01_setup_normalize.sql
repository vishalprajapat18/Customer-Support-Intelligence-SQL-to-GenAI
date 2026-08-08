-- ============================================================
-- Schema setup: normalize the flat source table into a
-- relational structure of four tables:
--   customers, products, ticket_subjects, tickets
--
-- Prerequisite: the raw CSV is loaded into a table named
-- raw_tickets (via the SQL Server Import Flat File wizard).
-- ============================================================


-- Preview the raw source table before normalizing.
SELECT TOP 5 * FROM raw_tickets;


-- ── CUSTOMERS ──────────────────────────────────────────────
-- One row per unique email. Some repeat customers have
-- inconsistent demographics across tickets (data quality issue)
-- — we take MAX() as a consistent single value per customer.
-- In production you'd flag this for the CRM team.

CREATE TABLE customers (
    customer_id   INT IDENTITY(1,1) PRIMARY KEY,
    email         NVARCHAR(255) NOT NULL,
    name          NVARCHAR(255),
    age           INT,
    gender        NVARCHAR(50)
);

INSERT INTO customers (email, name, age, gender)
SELECT
    Customer_Email,
    MAX(Customer_Name),
    MAX(Customer_Age),
    MAX(Customer_Gender)
FROM raw_tickets
GROUP BY Customer_Email;


-- ── PRODUCTS ───────────────────────────────────────────────
-- 42 unique products. We add a category column because ops
-- teams staff and train by product line, not individual SKU.
-- Category is inferred from product names — in production
-- you'd validate this mapping with the product team.

CREATE TABLE products (
    product_id    INT IDENTITY(1,1) PRIMARY KEY,
    product_name  NVARCHAR(255) NOT NULL,
    category      NVARCHAR(100)
);

INSERT INTO products (product_name, category)
SELECT DISTINCT
    Product_Purchased,
    CASE
        WHEN Product_Purchased IN ('iPhone','Sony Xperia','Samsung Galaxy','Google Pixel')
            THEN 'Smartphones'
        WHEN Product_Purchased IN ('MacBook Pro','Dell XPS','HP Pavilion',
            'Microsoft Surface','Lenovo ThinkPad','Asus ROG')
            THEN 'Laptops & Computers'
        WHEN Product_Purchased IN ('Amazon Kindle')
            THEN 'Tablets & E-Readers'
        WHEN Product_Purchased IN ('LG Smart TV','LG OLED','Sony 4K HDR TV')
            THEN 'TVs & Displays'
        WHEN Product_Purchased IN ('Apple AirPods','Bose QuietComfort','Bose SoundLink Speaker')
            THEN 'Audio'
        WHEN Product_Purchased IN ('Canon EOS','GoPro Hero','GoPro Action Camera',
            'Nikon D','Canon DSLR Camera')
            THEN 'Cameras & Drones'
        WHEN Product_Purchased IN ('Amazon Echo','Nest Thermostat','Roomba Robot Vacuum',
            'Philips Hue Lights','Fitbit Charge','Fitbit Versa Smartwatch',
            'Apple Watch','Garmin Forerunner','Xbox','Xbox Series X',
            'Nintendo Switch','Nintendo Switch Pro Controller',
            'Microsoft Xbox Controller','Ring Video Doorbell',
            'Dyson Vacuum Cleaner','Google Nest','Samsung Galaxy',
            'PlayStation','Sony PlayStation')
            THEN 'Smart Home & Wearables'
        WHEN Product_Purchased IN ('Autodesk AutoCAD','Adobe Photoshop','Microsoft Office')
            THEN 'Software & Peripherals'
        ELSE 'Other Electronics'
    END
FROM raw_tickets;


-- ── TICKET SUBJECTS ────────────────────────────────────────
-- 16 controlled values → lookup table.
-- Normalizing this prevents string mismatches and lets you
-- rename/regroup subjects without touching the tickets table.

CREATE TABLE ticket_subjects (
    subject_id   INT IDENTITY(1,1) PRIMARY KEY,
    subject_name NVARCHAR(255) NOT NULL
);

INSERT INTO ticket_subjects (subject_name)
SELECT DISTINCT Ticket_Subject
FROM raw_tickets;


-- ── TICKETS (fact table) ───────────────────────────────────
-- One row per support ticket. Foreign keys to all 3 dimension
-- tables. Only ticket-level fields live here.
-- TRY_CAST used on datetime fields to handle any bad values
-- gracefully instead of failing the whole insert.

CREATE TABLE tickets (
    ticket_id            INT PRIMARY KEY,
    customer_id          INT REFERENCES customers(customer_id),
    product_id           INT REFERENCES products(product_id),
    subject_id           INT REFERENCES ticket_subjects(subject_id),
    ticket_type          NVARCHAR(100),
    description          NVARCHAR(MAX),
    status               NVARCHAR(100),
    resolution           NVARCHAR(MAX),
    priority             NVARCHAR(50),
    channel              NVARCHAR(50),
    purchase_date        DATE,
    first_response_time  DATETIME,
    time_to_resolution   DATETIME,
    satisfaction_rating  FLOAT
);

INSERT INTO tickets (
    ticket_id, customer_id, product_id, subject_id,
    ticket_type, description, status, resolution,
    priority, channel, purchase_date,
    first_response_time, time_to_resolution, satisfaction_rating
)
SELECT
    r.Ticket_ID,
    c.customer_id,
    p.product_id,
    s.subject_id,
    r.Ticket_Type,
    r.Ticket_Description,
    r.Ticket_Status,
    r.Resolution,
    r.Ticket_Priority,
    r.Ticket_Channel,
    TRY_CAST(r.Date_of_Purchase AS DATE),
    TRY_CAST(r.First_Response_Time AS DATETIME),
    TRY_CAST(r.Time_to_Resolution AS DATETIME),
    r.Customer_Satisfaction_Rating
FROM raw_tickets r
INNER JOIN customers c ON r.Customer_Email = c.email
INNER JOIN products p ON r.Product_Purchased = p.product_name
INNER JOIN ticket_subjects s ON r.Ticket_Subject = s.subject_name;


-- ── VERIFY: row counts should match raw_tickets ────────────
SELECT 'customers'      AS tbl, COUNT(*) AS rows FROM customers      UNION ALL
SELECT 'products'       AS tbl, COUNT(*) AS rows FROM products        UNION ALL
SELECT 'ticket_subjects'AS tbl, COUNT(*) AS rows FROM ticket_subjects UNION ALL
SELECT 'tickets'        AS tbl, COUNT(*) AS rows FROM tickets         UNION ALL
SELECT 'raw_tickets'    AS tbl, COUNT(*) AS rows FROM raw_tickets;

