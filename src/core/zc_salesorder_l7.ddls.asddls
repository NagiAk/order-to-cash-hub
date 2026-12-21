@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Sales Order - Projection'
@Metadata.allowExtensions: true
@Search.searchable: true
@ObjectModel.semanticKey: [ 'SalesOrder' ]
define root view entity ZC_SalesOrder_L7
  provider contract transactional_query
  as projection on ZR_SalesOrder_L7
{
      @Search.defaultSearchElement: true
  key SalesOrder,
      @Search.defaultSearchElement: true
      @ObjectModel.text.element: [ 'CustomerName' ]
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_Customer_L7', element: 'Customer' }, useForValidation: true }]
      Customer,
      _Customer.CustomerName as CustomerName,
      @Search.defaultSearchElement: true
      CustomerReference,
      OrderDate,
      RequestedDeliveryDate,
      @ObjectModel.text.element: [ 'StatusText' ]
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_SalesOrderStatusVH_L7', element: 'OverallStatus' } }]
      OverallStatus,
      _Status.StatusText     as StatusText,
      StatusCriticality,
      NetAmount,
      Currency,
      CreatedBy,
      CreatedAt,
      LastChangedBy,
      LastChangedAt,

      _Items : redirected to composition child ZC_SalesOrderItem_L7,
      _Customer
}
