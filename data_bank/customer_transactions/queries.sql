/* --------------------
   Data Bank Case Study:
   Danny launches Data Bank, a digital bank that stores customers’ money 
   and data across a global network of nodes. The management team aims to 
   grow its customer base and forecast customers’ data storage needs.
   --------------------*/

/* --------------------
   B. Customer Transactions
   --------------------*/

   -- 1. What is the unique count and total amount for each transaction type?
   SELECT
   		txn_type, 
        COUNT(txn_type) AS n_transactions, -- each record is about a unique transaction
        SUM(txn_amount) AS total_amount
   FROM data_bank.customer_transactions
   GROUP BY txn_type;
   
   -- 2. What is the **average** **total historical deposit counts and amounts** for all customers?
   -- because data limits are linked to deposit amounts, calculating the historical average probes data needs
   -- find the totals for each customer, then find the average across customers
   WITH historical_totals AS (
    SELECT
   		customer_id, 
        COUNT(txn_type) AS total_count,
        SUM(txn_amount) AS total_amount
    FROM data_bank.customer_transactions
   	WHERE txn_type = 'deposit'
    GROUP BY customer_id
   )
   SELECT
   		FLOOR(AVG(total_count)) AS avg_total_deposit_count, 
        FLOOR(AVG(total_amount)) AS avg_total_deposit_amount
   FROM historical_totals;
   
   -- 3. For each month - how many Data Bank customers make **more than 1 deposit** and **either 1 purchase or 1 withdrawal** in a **single** month?
   -- call these customers "active customers" based on their high transactional activity
   WITH monthly_log AS (
    SELECT
   		TO_CHAR(txn_date, 'YYYY-MM') AS txn_month, 
        customer_id, 
        SUM(CASE WHEN txn_type = 'deposit' THEN 1 ELSE NULL END) AS n_deposits, 
        SUM(CASE WHEN txn_type = 'purchase' THEN 1 ELSE NULL END) AS n_purchases, 
        SUM(CASE WHEN txn_type = 'withdrawal' THEN 1 ELSE NULL END) AS n_withdrawals
    FROM data_bank.customer_transactions
    GROUP BY
   		txn_month, 
        customer_id
   )
   SELECT
   		txn_month, 
        COUNT(customer_id) AS n_active_customers
   FROM monthly_log
   WHERE n_deposits > 1 AND 
   		((n_purchases = 1 AND n_withdrawals IS NULL) OR
         (n_purchases IS NULL AND n_withdrawals = 1))
   GROUP BY txn_month
   ORDER BY txn_month;
   
   -- 4. What is the **closing balance** for each customer at the end of each month?
   -- to calculate the closing balance for each month, roll the closing balance from the previous month over and add the net amount in the current month
   -- since customers may not make transactions in each month, populate a monthly calendar for each customer before calculating the amounts
   CREATE TABLE customer_closing_balances AS
   WITH customer_date_ranges AS (
   	SELECT
   		customer_id, 
        DATE_TRUNC('month', MIN(txn_date)) AS first_month, -- TO_CHAR converts datetime to character and doesn't work well here
        DATE_TRUNC('month', MAX(txn_date)) AS last_month
   	FROM data_bank.customer_transactions
   	GROUP BY customer_id
   ), 
   customer_months AS (
   	SELECT
   		r.customer_id, 
        s.txn_month
   	FROM customer_date_ranges r
   	CROSS JOIN LATERAL GENERATE_SERIES( -- LATERAL allows me to reference data from the date range table
     	r.first_month, 
     	r.last_month, 
     	INTERVAL '1 month'
   	) AS s(txn_month)
   ), 
   customer_transaction_log AS (
   	SELECT
   		customer_id, 
        DATE_TRUNC('month', txn_date) AS txn_month, 
        SUM(
          CASE
          	WHEN txn_type = 'deposit' THEN txn_amount
          	ELSE -txn_amount
          END
        ) AS net_amount
   	FROM data_bank.customer_transactions
   	GROUP BY
   		customer_id, 
        txn_month
   ), 
   customer_monthly_totals AS (
   	SELECT
   		m.customer_id, 
        m.txn_month, 
        COALESCE(l.net_amount, 0) AS net_amount
   	FROM customer_months m
   	LEFT JOIN customer_transaction_log l ON
   		m.customer_id = l.customer_id AND
		m.txn_month = l.txn_month
   )
   SELECT
   		customer_id, 
        txn_month, 
        SUM(net_amount) OVER(
          PARTITION BY customer_id
          ORDER BY txn_month
        ) AS closing_balance
   FROM customer_monthly_totals
   ORDER BY
   		customer_id, 
        txn_month;
        
   SELECT
   		customer_id, 
        TO_CHAR(txn_month, 'YYYY-MM') AS txn_month, 
        closing_balance
   FROM customer_closing_balances
   LIMIT 100;
   
   -- 5. What is the percentage of customers who increase their closing balance by more than 5% at the end of the observation period?   
   -- for overall growth, consider customers whose closing balance at the end is over 5% greater than their closing balance at the beginning
   WITH customer_overall_growth AS (
   	SELECT
   		*, 
        FIRST_VALUE(closing_balance) OVER(
          PARTITION BY customer_id
          ORDER BY txn_month
        ) AS first_closing_balance, 
        LAST_VALUE(closing_balance) OVER(
          PARTITION BY customer_id
          ORDER BY txn_month
          ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING -- need to specify the bounds here otherwise the window stops at the current row!
        ) AS last_closing_balance
   	FROM customer_closing_balances
   )
   SELECT
   		COUNT(DISTINCT customer_id) FILTER (
          WHERE first_closing_balance > 0
        ) AS total_customers, -- focus on customers with meaningful starting balance
        COUNT(DISTINCT customer_id) FILTER (
          WHERE first_closing_balance > 0 AND
				(last_closing_balance - first_closing_balance) /
          		first_closing_balance > 0.05
        ) AS n_customers_with_overall_growth, 
        CONCAT(
          100 * 
          COUNT(DISTINCT customer_id) FILTER (
          	WHERE first_closing_balance > 0 AND
            	(last_closing_balance - first_closing_balance) /
          		first_closing_balance > 0.05
          ) / 
          COUNT(DISTINCT customer_id) FILTER (
            WHERE first_closing_balance > 0
          ), 
          '%'
        ) AS pct_customers_with_overall_growth
   FROM customer_overall_growth;