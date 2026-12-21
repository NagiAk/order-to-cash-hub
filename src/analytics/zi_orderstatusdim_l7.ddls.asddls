@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Order Status - Analytical Dimension'
@Metadata.ignorePropagatedAnnotations: true
@Analytics.dataCategory: #DIMENSION
@Analytics.internalName: #LOCAL
@ObjectModel.representativeKey: 'OverallStatus'
/* Texts come from the fixed values of domain ZOTC_STATUS_L7, as in the transactional app */
define view entity ZI_OrderStatusDim_L7
  as select from DDCDS_CUSTOMER_DOMAIN_VALUE_T( p_domain_name: 'ZOTC_STATUS_L7' )
{
      @ObjectModel.text.element: [ 'StatusText' ]
  key cast( value_low as zotc_status_l7 ) as OverallStatus,
      @Semantics.text: true
      text                                as StatusText
}
where
  language = $session.system_language
