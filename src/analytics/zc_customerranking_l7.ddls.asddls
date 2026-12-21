@AccessControl.authorizationCheck: #CHECK
@EndUserText.label: 'Customer ABC Ranking'
@Metadata.allowExtensions: true
@Search.searchable: true
define view entity ZC_CustomerRanking_L7
  as select from ZI_CustomerRanking_L7
  association [0..*] to ZI_SalesRegionAuth_L7 as _RegionAuth on $projection.SalesRegion = _RegionAuth.SalesRegion
{
      @ObjectModel.text.element: [ 'CustomerName' ]
      @Search.defaultSearchElement: true
  key Customer,
      @Semantics.text: true
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      CustomerName,
      SalesRegion,
      @Semantics.amount.currencyCode: 'Currency'
      Revenue,
      Currency,
      NumberOfOrders,
      RevenueRank,
      RevenueShare,
      CumulativeShare,
      AbcClass,

      /* UI criticality: A green, B amber, C neutral */
      cast( case AbcClass
              when 'A' then 3
              when 'B' then 2
              else 0
            end as abap.int1 ) as AbcCriticality,

      _RegionAuth
}
