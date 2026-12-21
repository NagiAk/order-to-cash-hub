@AccessControl.authorizationCheck: #CHECK
@EndUserText.label: 'Sales Order Item - Analytical Cube'
@Metadata.ignorePropagatedAnnotations: true
@Analytics.dataCategory: #CUBE
@Analytics.internalName: #LOCAL
/* One row per order item. Header and customer attributes are joined in, so every
   measure can be sliced by customer, region, product, status and period. */
define view entity ZI_SalesOrderItemCube_L7
  as select from zotc_item_l7  as Item
    inner join   zotc_order_l7 as SalesOrder on SalesOrder.order_id = Item.order_id
    inner join   zotc_cust_l7  as Customer   on Customer.customer_id = SalesOrder.customer_id
    inner join   zotc_prod_l7  as Product    on Product.product_id = Item.product_id

  association [0..1] to ZI_CustomerDim_L7     as _Customer    on $projection.Customer = _Customer.Customer
  association [0..1] to ZI_ProductDim_L7      as _Product     on $projection.Product = _Product.Product
  association [0..1] to ZI_OrderStatusDim_L7  as _Status      on $projection.OverallStatus = _Status.OverallStatus
  association [0..1] to I_Country             as _Country     on $projection.Country = _Country.Country
  association [0..*] to ZI_SalesRegionAuth_L7 as _RegionAuth  on $projection.SalesRegion = _RegionAuth.SalesRegion
{
  key Item.order_id                                              as SalesOrder,
  key Item.item_no                                               as SalesOrderItem,

      /* ---- dimensions ---- */
      @ObjectModel.foreignKey.association: '_Customer'
      SalesOrder.customer_id                                     as Customer,
      @ObjectModel.foreignKey.association: '_Country'
      Customer.country                                           as Country,
      Customer.sales_region                                      as SalesRegion,
      @ObjectModel.foreignKey.association: '_Product'
      Item.product_id                                            as Product,
      Product.category                                           as ProductCategory,
      @ObjectModel.foreignKey.association: '_Status'
      SalesOrder.status                                          as OverallStatus,

      /* ---- time ---- */
      SalesOrder.order_date                                      as OrderDate,
      @Semantics.calendar.year: true
      cast( substring( SalesOrder.order_date, 1, 4 ) as abap.numc(4) ) as CalendarYear,
      @Semantics.calendar.month: true
      cast( substring( SalesOrder.order_date, 5, 2 ) as abap.numc(2) ) as CalendarMonth,
      @Semantics.calendar.yearMonth: true
      cast( substring( SalesOrder.order_date, 1, 6 ) as abap.numc(6) ) as YearMonth,
      @Semantics.calendar.quarter: true
      cast( case substring( SalesOrder.order_date, 5, 2 )
              when '01' then '1' when '02' then '1' when '03' then '1'
              when '04' then '2' when '05' then '2' when '06' then '2'
              when '07' then '3' when '08' then '3' when '09' then '3'
              else '4'
            end as abap.numc(1) )                               as CalendarQuarter,

      /* ---- measures ---- */
      @Semantics.amount.currencyCode: 'Currency'
      @Aggregation.default: #SUM
      Item.net_amount                                            as NetAmount,
      Item.currency                                              as Currency,

      @Semantics.quantity.unitOfMeasure: 'Unit'
      @Aggregation.default: #SUM
      Item.quantity                                              as Quantity,
      Item.unit                                                  as Unit,

      @EndUserText.label: 'Number of Items'
      @Aggregation.default: #SUM
      cast( 1 as abap.int4 )                                     as NumberOfItems,

      @EndUserText.label: 'Number of Orders'
      @Aggregation.default: #COUNT_DISTINCT
      @Aggregation.referenceElement: [ 'SalesOrder' ]
      cast( 1 as abap.int4 )                                     as NumberOfOrders,

      _Customer,
      _Product,
      _Status,
      _Country,
      _RegionAuth
}
