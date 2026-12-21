@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Sales Order Item'
@Metadata.ignorePropagatedAnnotations: true
define view entity ZR_SalesOrderItem_L7
  as select from zotc_item_l7
  association        to parent ZR_SalesOrder_L7 as _SalesOrder on $projection.SalesOrder = _SalesOrder.SalesOrder
  association [0..1] to ZI_Product_L7           as _Product    on $projection.Product = _Product.Product
{
  key order_id   as SalesOrder,
  key item_no    as SalesOrderItem,
      product_id as Product,
      @Semantics.quantity.unitOfMeasure: 'Unit'
      quantity   as Quantity,
      unit       as Unit,
      @Semantics.amount.currencyCode: 'Currency'
      unit_price as UnitPrice,
      @Semantics.amount.currencyCode: 'Currency'
      net_amount as NetAmount,
      currency   as Currency,

      _SalesOrder,
      _Product
}
