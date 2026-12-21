@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Customer'
@ObjectModel.representativeKey: 'Customer'
@ObjectModel.resultSet.sizeCategory: #XS
@Search.searchable: true
define view entity ZI_Customer_L7
  as select from zotc_cust_l7
{
      @ObjectModel.text.element: [ 'CustomerName' ]
      @Search.defaultSearchElement: true
  key customer_id  as Customer,
      @Semantics.text: true
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      name         as CustomerName,
      city         as CityName,
      country      as Country,
      sales_region as SalesRegion,
      @Semantics.amount.currencyCode: 'Currency'
      credit_limit as CreditLimit,
      currency     as Currency,
      is_blocked   as IsBlocked
}
