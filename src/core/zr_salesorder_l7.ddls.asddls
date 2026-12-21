@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Sales Order'
@Metadata.ignorePropagatedAnnotations: true
/* Read side of the unmanaged BO: RAP reads the table directly, writes go through ZCL_OTC_ORDER_API_L7 */
define root view entity ZR_SalesOrder_L7
  as select from zotc_order_l7
  composition [0..*] of ZR_SalesOrderItem_L7     as _Items
  association [0..1] to ZI_Customer_L7           as _Customer on $projection.Customer = _Customer.Customer
  association [0..1] to ZI_SalesOrderStatusVH_L7 as _Status   on $projection.OverallStatus = _Status.OverallStatus
  association [0..1] to I_Currency               as _Currency on $projection.Currency = _Currency.Currency
{
  key order_id           as SalesOrder,
      customer_id        as Customer,
      customer_reference as CustomerReference,
      order_date         as OrderDate,
      requested_date     as RequestedDeliveryDate,
      status             as OverallStatus,

      /* UI criticality: 0 neutral, 1 negative, 2 critical, 3 positive */
      cast( case status
              when 'R' then 3
              when 'B' then 2
              when 'X' then 1
              else 0
            end as abap.int1 ) as StatusCriticality,

      @Semantics.amount.currencyCode: 'Currency'
      net_amount         as NetAmount,
      currency           as Currency,

      @Semantics.user.createdBy: true
      created_by         as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      created_at         as CreatedAt,
      @Semantics.user.localInstanceLastChangedBy: true
      last_changed_by    as LastChangedBy,
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at    as LastChangedAt,

      _Items,
      _Customer,
      _Status,
      _Currency
}
