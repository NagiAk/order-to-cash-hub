@EndUserText.label: 'Customer ABC Ranking (AMDP table function)'
@ClientHandling.type: #CLIENT_DEPENDENT
@ClientHandling.algorithm: #SESSION_VARIABLE
/* Ranks customers by the net value of their released orders and classifies them
   A (top 80 % of revenue), B (next 15 %) and C (the rest). Implemented in SQLScript,
   because running totals over a ranked set are what window functions are for. */
define table function ZI_CustomerRanking_L7
returns
{
  client          : abap.clnt;
  Customer        : abap.char(10);
  CustomerName    : abap.char(80);
  SalesRegion     : abap.char(4);
  @Semantics.amount.currencyCode: 'Currency'
  Revenue         : abap.curr(15,2);
  Currency        : abap.cuky;
  NumberOfOrders  : abap.int4;
  RevenueRank     : abap.int4;
  RevenueShare    : abap.dec(5,2);
  CumulativeShare : abap.dec(5,2);
  AbcClass        : abap.char(1);
}
implemented by method zcl_otc_customer_ranking_l7=>get_ranking;
