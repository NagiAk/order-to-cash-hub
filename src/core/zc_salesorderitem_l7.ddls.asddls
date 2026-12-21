@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Sales Order Item - Projection'
@Metadata.allowExtensions: true
@ObjectModel.semanticKey: [ 'SalesOrderItem' ]
define view entity ZC_SalesOrderItem_L7
  as projection on ZR_SalesOrderItem_L7
{
  key SalesOrder,
  key SalesOrderItem,
      @ObjectModel.text.element: [ 'ProductName' ]
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_Product_L7', element: 'Product' }, useForValidation: true }]
      Product,
      _Product.ProductName as ProductName,
      Quantity,
      Unit,
      UnitPrice,
      NetAmount,
      Currency,

      _SalesOrder : redirected to parent ZC_SalesOrder_L7,
      _Product
}
