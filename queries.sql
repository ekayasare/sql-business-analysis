-- SQL Business Analysis: Chinook digital music store (SQLite)
-- Each query answers one business question. Run with run_queries.py.

-- Q1. How has revenue trended by year, and what is year-over-year growth?
WITH yearly AS (
  SELECT CAST(strftime('%Y', InvoiceDate) AS INTEGER) AS year,
         COUNT(*) AS invoices,
         ROUND(SUM(Total), 2) AS revenue
  FROM Invoice
  GROUP BY year
)
SELECT year, invoices, revenue,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY year))
             / LAG(revenue) OVER (ORDER BY year), 1) AS yoy_growth_pct
FROM yearly
ORDER BY year;

-- Q2. Which countries generate the most revenue, and what share of total?
SELECT BillingCountry AS country,
       COUNT(*) AS invoices,
       ROUND(SUM(Total), 2) AS revenue,
       ROUND(100.0 * SUM(Total) / SUM(SUM(Total)) OVER (), 1) AS pct_of_revenue
FROM Invoice
GROUP BY BillingCountry
ORDER BY revenue DESC
LIMIT 10;

-- Q3. Who are the top 10 customers by lifetime spend?
SELECT c.CustomerId,
       c.FirstName || ' ' || c.LastName AS customer,
       c.Country,
       COUNT(i.InvoiceId) AS orders,
       ROUND(SUM(i.Total), 2) AS lifetime_spend,
       ROUND(AVG(i.Total), 2) AS avg_order_value
FROM Customer c
JOIN Invoice i ON i.CustomerId = c.CustomerId
GROUP BY c.CustomerId
ORDER BY lifetime_spend DESC
LIMIT 10;

-- Q4. Which genres drive revenue? (join through tracks)
SELECT g.Name AS genre,
       SUM(il.Quantity) AS units_sold,
       ROUND(SUM(il.UnitPrice * il.Quantity), 2) AS revenue,
       ROUND(100.0 * SUM(il.UnitPrice * il.Quantity)
             / SUM(SUM(il.UnitPrice * il.Quantity)) OVER (), 1) AS pct_of_revenue
FROM InvoiceLine il
JOIN Track t ON t.TrackId = il.TrackId
JOIN Genre g ON g.GenreId = t.GenreId
GROUP BY g.Name
ORDER BY revenue DESC
LIMIT 10;

-- Q5. Who are the top 10 artists by revenue?
SELECT ar.Name AS artist,
       SUM(il.Quantity) AS units_sold,
       ROUND(SUM(il.UnitPrice * il.Quantity), 2) AS revenue
FROM InvoiceLine il
JOIN Track t ON t.TrackId = il.TrackId
JOIN Album al ON al.AlbumId = t.AlbumId
JOIN Artist ar ON ar.ArtistId = al.ArtistId
GROUP BY ar.Name
ORDER BY revenue DESC
LIMIT 10;

-- Q6. What is the best-selling track in each genre? (window function)
WITH track_sales AS (
  SELECT g.Name AS genre, t.Name AS track,
         SUM(il.Quantity) AS units,
         ROUND(SUM(il.UnitPrice * il.Quantity), 2) AS revenue,
         ROW_NUMBER() OVER (PARTITION BY g.Name
                            ORDER BY SUM(il.UnitPrice * il.Quantity) DESC) AS rn
  FROM InvoiceLine il
  JOIN Track t ON t.TrackId = il.TrackId
  JOIN Genre g ON g.GenreId = t.GenreId
  GROUP BY g.Name, t.Name
)
SELECT genre, track, units, revenue
FROM track_sales
WHERE rn = 1
ORDER BY revenue DESC
LIMIT 10;

-- Q7. Monthly revenue trend with a 3-month rolling average (2013)
WITH monthly AS (
  SELECT strftime('%Y-%m', InvoiceDate) AS month,
         ROUND(SUM(Total), 2) AS revenue
  FROM Invoice
  WHERE InvoiceDate >= '2013-01-01'
  GROUP BY month
)
SELECT month, revenue,
       ROUND(AVG(revenue) OVER (ORDER BY month
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS rolling_3mo_avg
FROM monthly
ORDER BY month;

-- Q8. Customer segmentation by lifetime spend (NTILE quartiles)
WITH spend AS (
  SELECT c.CustomerId,
         c.FirstName || ' ' || c.LastName AS customer,
         ROUND(SUM(i.Total), 2) AS lifetime_spend
  FROM Customer c
  JOIN Invoice i ON i.CustomerId = c.CustomerId
  GROUP BY c.CustomerId
),
segmented AS (
  SELECT *, NTILE(4) OVER (ORDER BY lifetime_spend DESC) AS quartile
  FROM spend
)
SELECT quartile,
       COUNT(*) AS customers,
       ROUND(SUM(lifetime_spend), 2) AS revenue,
       ROUND(100.0 * SUM(lifetime_spend) / SUM(SUM(lifetime_spend)) OVER (), 1) AS pct_of_revenue,
       ROUND(AVG(lifetime_spend), 2) AS avg_spend
FROM segmented
GROUP BY quartile
ORDER BY quartile;

-- Q9. Repeat purchase behavior: time between first and last order per customer
SELECT c.FirstName || ' ' || c.LastName AS customer,
       COUNT(i.InvoiceId) AS orders,
       MIN(date(i.InvoiceDate)) AS first_order,
       MAX(date(i.InvoiceDate)) AS last_order,
       CAST(julianday(MAX(i.InvoiceDate)) - julianday(MIN(i.InvoiceDate)) AS INTEGER) AS days_active
FROM Customer c
JOIN Invoice i ON i.CustomerId = c.CustomerId
GROUP BY c.CustomerId
HAVING orders >= 7
ORDER BY orders DESC, days_active DESC
LIMIT 10;

-- Q10. Which sales support reps manage the most customer revenue?
SELECT e.FirstName || ' ' || e.LastName AS support_rep,
       e.Title,
       COUNT(DISTINCT c.CustomerId) AS customers,
       COUNT(i.InvoiceId) AS invoices,
       ROUND(SUM(i.Total), 2) AS revenue
FROM Employee e
JOIN Customer c ON c.SupportRepId = e.EmployeeId
JOIN Invoice i ON i.CustomerId = c.CustomerId
GROUP BY e.EmployeeId
ORDER BY revenue DESC;

-- Q11. Catalog performance: what share of tracks have never sold?
SELECT COUNT(*) AS total_tracks,
       SUM(CASE WHEN TrackId IN (SELECT TrackId FROM InvoiceLine) THEN 1 ELSE 0 END) AS tracks_sold,
       SUM(CASE WHEN TrackId NOT IN (SELECT TrackId FROM InvoiceLine) THEN 1 ELSE 0 END) AS tracks_never_sold,
       ROUND(100.0 * SUM(CASE WHEN TrackId NOT IN (SELECT TrackId FROM InvoiceLine) THEN 1 ELSE 0 END)
             / COUNT(*), 1) AS pct_never_sold
FROM Track;

-- Q12. Average order value and basket size by country (min 10 invoices)
SELECT i.BillingCountry AS country,
       COUNT(DISTINCT i.InvoiceId) AS invoices,
       ROUND(AVG(i.Total), 2) AS avg_order_value,
       ROUND(AVG(basket.items), 2) AS avg_items_per_order
FROM Invoice i
JOIN (SELECT InvoiceId, SUM(Quantity) AS items
      FROM InvoiceLine GROUP BY InvoiceId) basket
  ON basket.InvoiceId = i.InvoiceId
GROUP BY i.BillingCountry
HAVING invoices >= 10
ORDER BY avg_order_value DESC;
