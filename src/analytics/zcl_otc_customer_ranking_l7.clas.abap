"! <p class="shorttext synchronized">Order-to-Cash - Customer Ranking (AMDP)</p>
"! Implements the CDS table function ZI_CUSTOMERRANKING_L7 in SQLScript.
"! <ol>
"!   <li>Revenue per customer from <strong>released</strong> orders only</li>
"!   <li>Customers without released orders are kept with revenue 0</li>
"!   <li>RANK() and running totals (window functions) per currency</li>
"!   <li>ABC class from the revenue share that comes <em>before</em> the customer:
"!       below 80 % = A, below 95 % = B, otherwise C - so the top customer is always A</li>
"! </ol>
CLASS zcl_otc_customer_ranking_l7 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_amdp_marker_hdb.

    CLASS-METHODS get_ranking FOR TABLE FUNCTION zi_customerranking_l7.
ENDCLASS.


CLASS zcl_otc_customer_ranking_l7 IMPLEMENTATION.

  METHOD get_ranking
    BY DATABASE FUNCTION FOR HDB
    LANGUAGE SQLSCRIPT
    OPTIONS READ-ONLY
    USING zotc_order_l7 zotc_cust_l7.

    -- 1) released revenue per customer
    lt_revenue = SELECT customer_id,
                        SUM( net_amount ) AS revenue,
                        COUNT( * )        AS order_count
                   FROM zotc_order_l7
                  WHERE client = SESSION_CONTEXT( 'CDS_CLIENT' )
                    AND status = 'R'
                  GROUP BY customer_id;

    -- 2) every customer, with or without revenue
    lt_customers = SELECT c.client,
                          c.customer_id,
                          c.name,
                          c.sales_region,
                          c.currency,
                          COALESCE( r.revenue, 0 )     AS revenue,
                          COALESCE( r.order_count, 0 ) AS order_count
                     FROM zotc_cust_l7 AS c
                     LEFT OUTER JOIN :lt_revenue AS r
                       ON r.customer_id = c.customer_id
                    WHERE c.client = SESSION_CONTEXT( 'CDS_CLIENT' );

    -- 3) rank and running share; amounts are only comparable within one currency
    lt_ranked = SELECT client,
                       customer_id,
                       name,
                       sales_region,
                       currency,
                       revenue,
                       order_count,
                       RANK( ) OVER ( PARTITION BY currency ORDER BY revenue DESC ) AS revenue_rank,
                       revenue * 100
                         / NULLIF( SUM( revenue ) OVER ( PARTITION BY currency ), 0 ) AS share,
                       SUM( revenue ) OVER ( PARTITION BY currency
                                             ORDER BY revenue DESC, customer_id
                                             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW ) * 100
                         / NULLIF( SUM( revenue ) OVER ( PARTITION BY currency ), 0 ) AS cumulative_share
                  FROM :lt_customers;

    -- 4) ABC class from the share accumulated before this customer
    RETURN SELECT client,
                  customer_id                                             AS customer,
                  name                                                    AS customername,
                  sales_region                                            AS salesregion,
                  CAST( revenue AS DECIMAL( 15, 2 ) )                     AS revenue,
                  currency,
                  CAST( order_count AS INTEGER )                          AS numberoforders,
                  CAST( revenue_rank AS INTEGER )                         AS revenuerank,
                  CAST( COALESCE( share, 0 ) AS DECIMAL( 5, 2 ) )            AS revenueshare,
                  CAST( COALESCE( cumulative_share, 0 ) AS DECIMAL( 5, 2 ) ) AS cumulativeshare,
                  CASE WHEN revenue = 0                         THEN 'C'
                       WHEN cumulative_share - share < 80       THEN 'A'
                       WHEN cumulative_share - share < 95       THEN 'B'
                       ELSE 'C'
                  END                                                     AS abcclass
             FROM :lt_ranked
            ORDER BY currency, revenue_rank;
  ENDMETHOD.

ENDCLASS.
