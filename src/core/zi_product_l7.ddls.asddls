@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Product'
@ObjectModel.representativeKey: 'Product'
@ObjectModel.resultSet.sizeCategory: #XS
@Search.searchable: true
define view entity ZI_Product_L7
  as select from zotc_prod_l7
{
      @ObjectModel.text.element: [ 'ProductName' ]
      @Search.defaultSearchElement: true
  key product_id as Product,
      @Semantics.text: true
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      name       as ProductName,
      category   as ProductCategory,
      base_unit  as BaseUnit,
      @Semantics.amount.currencyCode: 'Currency'
      price      as Price,
      currency   as Currency
}
