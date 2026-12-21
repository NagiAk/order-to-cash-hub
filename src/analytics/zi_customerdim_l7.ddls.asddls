@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Customer - Analytical Dimension'
@Metadata.ignorePropagatedAnnotations: true
@Analytics.dataCategory: #DIMENSION
@Analytics.internalName: #LOCAL
@ObjectModel.representativeKey: 'Customer'
define view entity ZI_CustomerDim_L7
  as select from zotc_cust_l7
  association [0..1] to I_Country as _Country on $projection.Country = _Country.Country
{
      @ObjectModel.text.element: [ 'CustomerName' ]
  key customer_id  as Customer,
      @Semantics.text: true
      name         as CustomerName,
      city         as CityName,
      @ObjectModel.foreignKey.association: '_Country'
      country      as Country,
      sales_region as SalesRegion,
      is_blocked   as IsBlocked,

      _Country
}
