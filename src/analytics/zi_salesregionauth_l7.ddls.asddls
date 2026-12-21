@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Sales Region Authorization per User'
@Metadata.ignorePropagatedAnnotations: true
/* Read by the access control roles: a user sees the sales regions listed here for them */
define view entity ZI_SalesRegionAuth_L7
  as select from zotc_regauth_l7
{
  key user_name    as UserName,
  key sales_region as SalesRegion
}
