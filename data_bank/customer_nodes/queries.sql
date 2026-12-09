/* --------------------
   Data Bank Case Study:
   Danny launches Data Bank, a digital bank that stores customers’ money 
   and data across a global network of nodes. The management team aims to 
   grow its customer base and forecast customers’ data storage needs.
   --------------------*/
   
/* --------------------
   A. Customer Nodes
   --------------------*/
   
   -- As this example illustrates, customers are reassigned to different nodes within their region every few days to reduce the risk of hacking
   -- Note that both start and end dates are inclusive (each new assignment begins one day after the previous assignment ends), and the current node's end date is assigned the placeholder value 9999-12-31
   SELECT *
   FROM data_bank.customer_nodes
   WHERE customer_id = 3;
   
   -- 1. How many unique nodes are there on the Data Bank system?
   -- because node_id can repeat across regions, we need to count unique nodes by region and then sum them up
   WITH nodes_by_region AS (
   	SELECT
   		COUNT(DISTINCT node_id) AS n_nodes
   	FROM data_bank.customer_nodes
   	GROUP BY region_id
   )
   SELECT
   		SUM(n_nodes) AS total_unique_nodes
   FROM nodes_by_region;
   
   -- 2. What is the number of nodes per region?
   -- Each region has the same number of nodes
   SELECT
   		r.region_name AS region,
        COUNT(DISTINCT n.node_id) AS n_nodes
   FROM data_bank.customer_nodes n
   JOIN data_bank.regions r ON n.region_id = r.region_id
   GROUP BY r.region_name;
   
   -- 3. How many customers are allocated to each region?
   -- we disregard start and end dates and see how many customers have **ever** been allocated to each region
   SELECT
   		r.region_name AS region,
        COUNT(customer_id) AS n_customers
   FROM data_bank.customer_nodes n
   JOIN data_bank.regions r ON n.region_id = r.region_id
   GROUP BY r.region_name
   ORDER BY n_customers DESC; -- Australia has had the largest customer base, while Europe has had the smallest and may offer the greatest growth potential
   
   -- 4. How many days on average are customers reallocated to a different node?
   -- reallocation takes 16 days on average overall
   WITH reallocation_days AS (
    SELECT
     	*,
     	(end_date - start_date) + 1 AS days_till_reallocate
    FROM data_bank.customer_nodes
    WHERE end_date <> '9999-12-31' -- focus on completed reallocations
   )
   SELECT
   		CEIL(AVG(days_till_reallocate)) AS avg_reallocation_days
   FROM reallocation_days;
   
   -- surprisingly, reallocation days average to 16 days for each region as well
   WITH reallocation_days AS (
    SELECT
     	*,
     	(end_date - start_date) + 1 AS days_till_reallocate
    FROM data_bank.customer_nodes
    WHERE end_date <> '9999-12-31' -- focus on completed reallocations
   )
   SELECT
   		r.region_name AS region,
   		CEIL(AVG(d.days_till_reallocate)) AS avg_reallocation_days
   FROM reallocation_days d
   JOIN data_bank.regions r ON d.region_id = r.region_id
   GROUP BY r.region_name;
   
   -- 5. What is the median, 80th and 95th percentile for this same reallocation days metric **for each region**?
   SELECT
   		r.region_name, 
        PERCENTILE_DISC(0.50) WITHIN GROUP (ORDER BY (n.end_date - n.start_date) + 1) AS median_reallocation_days, 
        PERCENTILE_DISC(0.80) WITHIN GROUP (ORDER BY (n.end_date - n.start_date) + 1) AS p80_reallocation_days, 
        PERCENTILE_DISC(0.95) WITHIN GROUP (ORDER BY (n.end_date - n.start_date) + 1) AS p95_reallocation_days
   FROM data_bank.customer_nodes n
   JOIN data_bank.regions r ON n.region_id = r.region_id
   WHERE n.end_date <> '9999-12-31'
   GROUP BY r.region_name;