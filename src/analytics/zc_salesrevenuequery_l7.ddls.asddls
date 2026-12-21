@AccessControl.authorizationCheck: #NOT_ALLOWED
@EndUserText.label: 'Sales Revenue Query'
/* Default layout: regions and customers in the rows, years in the columns.
   Every #FREE characteristic can be dragged into the layout in the data preview.
   Authorization comes from the access control on the cube. */
define transient view entity ZC_SalesRevenueQuery_L7
  provider contract analytical_query
  as projection on ZI_SalesOrderItemCube_L7
{
      @AnalyticsDetails.query.axis: #ROWS
      SalesRegion,
      @AnalyticsDetails.query.axis: #ROWS
      Customer,
      @AnalyticsDetails.query.axis: #COLUMNS
      CalendarYear,

      @AnalyticsDetails.query.axis: #FREE
      Country,
      @AnalyticsDetails.query.axis: #FREE
      ProductCategory,
      @AnalyticsDetails.query.axis: #FREE
      Product,
      @AnalyticsDetails.query.axis: #FREE
      OverallStatus,
      @AnalyticsDetails.query.axis: #FREE
      CalendarQuarter,
      @AnalyticsDetails.query.axis: #FREE
      YearMonth,

      Currency,
      Unit,

      NetAmount,
      Quantity,
      NumberOfOrders,
      NumberOfItems
}
