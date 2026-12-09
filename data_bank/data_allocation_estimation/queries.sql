/* --------------------
   Data Bank Case Study:
   Danny launches Data Bank, a digital bank that stores customers’ money 
   and data across a global network of nodes. The management team aims to 
   grow its customer base and forecast customers’ data storage needs.
   --------------------*/

/* --------------------
   C. Data Allocation Estimation
   --------------------*/
   
   -- The Data Bank team has developed three data allocation strategies and wants to estimate how much data needs to be provisioned each month under each strategy. The three strategies are:
   -- 1. Allocate data based on the account balance at the end of the previous month.
   -- 2. Allocate data based on the average account balance over the previous 30 days.
   -- 3. Update data allocation in real time.
   
   -- (1) Calculate each customer's running balance and determine how much data they would be allocated each day under each strategy
   CREATE TABLE customer_running_balances AS
   WITH customer_start_dates AS (
     SELECT
   		customer_id, 
        MIN(txn_date) AS start_date
     FROM data_bank.customer_transactions
     GROUP BY customer_id
   ), 
   customer_end_dates AS (
     SELECT 
     	MAX(txn_date) AS end_date
     FROM data_bank.customer_transactions
   ),
   customer_dates AS (
   	 SELECT
   		s.customer_id, 
        d.date::DATE AS date
     FROM customer_start_dates s
     CROSS JOIN customer_end_dates e
     CROSS JOIN LATERAL GENERATE_SERIES(
     	s.start_date, 
     	e.end_date, 
     	INTERVAL '1 day'
   	 ) AS d(date)
   ), 
   customer_daily_transactions AS (
   	 SELECT
   		customer_id, 
        txn_date, 
        SUM(
        	CASE
        		WHEN txn_type = 'deposit' THEN txn_amount
            	ELSE -txn_amount
        	END
        ) AS net_txn_amount -- **handle days where a customer makes multiple transactions**
     FROM data_bank.customer_transactions
     GROUP BY 
     	customer_id, 
     	txn_date
   )
   SELECT
   		d.customer_id, 
        d.date, 
        COALESCE(t.net_txn_amount, 0) AS txn_amount, 
        SUM(COALESCE(t.net_txn_amount, 0)) OVER(
          PARTITION BY d.customer_id
          ORDER BY d.date
          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS running_balance
   FROM customer_dates d
   LEFT JOIN customer_daily_transactions t ON 
   		d.customer_id = t.customer_id AND
        d.date = t.txn_date;
   
   -- verify that each customer has exactly one record per day
   SELECT
   		customer_id,
    	date,
    	COUNT(*)
   FROM customer_running_balances
   GROUP BY 
   		customer_id, 
        date
   HAVING COUNT(*) > 1;

   
   WITH customer_rolling_avg AS (
     SELECT
        customer_id,
        date,
        running_balance,
        AVG(running_balance) OVER (
            PARTITION BY customer_id
            ORDER BY date
            ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING -- calculate the average with fewer days when the customer is active for less than 30 days
        ) AS avg_balance_prev_30d
     FROM customer_running_balances
   ),
   customer_closing_balances AS (
     SELECT
   		DISTINCT customer_id, 
        DATE_TRUNC('month', date)::DATE AS month, 
        LAST_VALUE(running_balance) OVER(
          PARTITION BY 
          	customer_id, 
          	DATE_TRUNC('month', date)
          ORDER BY date
          ROWS 
          	BETWEEN UNBOUNDED PRECEDING 
          	AND UNBOUNDED FOLLOWING
        ) AS closing_balance
     FROM customer_running_balances
   )
   SELECT
   		a.customer_id, 
        a.date, 
        a.running_balance, 
        
        -- option 1: allocate the previous month's closing balance
        GREATEST(COALESCE(b.closing_balance, 0), 0) AS data_to_allocate_option1, -- GREATEST helps enforce the minimum allocation amount to be 0
        
        -- option 2: allocate the average balance over the previous 30 days
        CEIL(GREATEST(COALESCE(a.avg_balance_prev_30d, 0), 0)) AS data_to_allocate_option2,
        
        -- option 3: allocate the current account balance
        GREATEST(a.running_balance, 0) AS data_to_allocate_option3
        
   FROM customer_rolling_avg a
   LEFT JOIN customer_closing_balances b ON 
   		a.customer_id = b.customer_id AND
        DATE_TRUNC('month', a.date) = b.month + INTERVAL '1 month'
   ORDER BY 
   		a.customer_id, 
        a.date;


   -- (2) Since customers join Data Bank on different dates, allocation data may not be available for every day of every month. Analyzing the distribution of daily allocations instead of the monthly total may help improve the accuracy of data provisioning estimates
   -- Calculate the total daily allocation across all customers under each strategy, then determine the mean and peak daily requirements for each month
   WITH daily_totals AS (
   	 SELECT
   		date, 
        SUM(data_to_allocate_option1) AS total_data_option1,
        SUM(data_to_allocate_option2) AS total_data_option2,
        SUM(data_to_allocate_option3) AS total_data_option3
     FROM customer_data_allocations
     GROUP BY date
   )
   SELECT
   		TO_CHAR(DATE_TRUNC('month', date), 'YYYY-MM') AS month, 
        MAX(total_data_option1) AS max_provisioning_option1, 
        MAX(total_data_option2) AS max_provisioning_option2,
        MAX(total_data_option3) AS max_provisioning_option3
   FROM daily_totals
   GROUP BY DATE_TRUNC('month', date)
   ORDER BY month;
   
   WITH daily_totals AS (
   	 SELECT
   		date, 
        SUM(data_to_allocate_option1) AS total_data_option1,
        SUM(data_to_allocate_option2) AS total_data_option2,
        SUM(data_to_allocate_option3) AS total_data_option3
     FROM customer_data_allocations
     GROUP BY date
   )
   SELECT
   		TO_CHAR(DATE_TRUNC('month', date), 'YYYY-MM') AS month, 
        CEIL(AVG(total_data_option1)) AS avg_provisioning_option1, 
        CEIL(AVG(total_data_option2)) AS avg_provisioning_option2,
        CEIL(AVG(total_data_option3)) AS avg_provisioning_option3
   FROM daily_totals
   GROUP BY DATE_TRUNC('month', date)
   ORDER BY month;
   
   -- look into percentiles as well
   -- looks like more data need to be provisioned in March regardless of allocation strategy
   WITH daily_totals AS (
   	 SELECT
   		date, 
        SUM(data_to_allocate_option1) AS total_data_option1,
        SUM(data_to_allocate_option2) AS total_data_option2,
        SUM(data_to_allocate_option3) AS total_data_option3
     FROM customer_data_allocations
     GROUP BY date
   )
   SELECT
   		TO_CHAR(DATE_TRUNC('month', date), 'YYYY-MM') AS month, 
        PERCENTILE_DISC(ARRAY[0.25, 0.5, 0.75]) WITHIN GROUP (ORDER BY total_data_option1) AS iqr_provisioning_option1, 
        PERCENTILE_DISC(ARRAY[0.25, 0.5, 0.75]) WITHIN GROUP (ORDER BY total_data_option2) AS iqr_provisioning_option2,
        PERCENTILE_DISC(ARRAY[0.25, 0.5, 0.75]) WITHIN GROUP (ORDER BY total_data_option3) AS iqr_provisioning_option3
   FROM daily_totals
   GROUP BY DATE_TRUNC('month', date)
   ORDER BY month;