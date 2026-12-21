@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Sales Order Status - Value Help'
@ObjectModel.resultSet.sizeCategory: #XS
/* Reads the fixed values of domain ZOTC_STATUS_L7, so status texts are maintained in one place */
define view entity ZI_SalesOrderStatusVH_L7
  as select from DDCDS_CUSTOMER_DOMAIN_VALUE_T( p_domain_name: 'ZOTC_STATUS_L7' )
{
      @ObjectModel.text.element: [ 'StatusText' ]
  key cast( value_low as zotc_status_l7 ) as OverallStatus,
      @Semantics.text: true
      text                                as StatusText
}
where
  language = $session.system_language
