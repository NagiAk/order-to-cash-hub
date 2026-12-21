@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Product - Analytical Dimension'
@Metadata.ignorePropagatedAnnotations: true
@Analytics.dataCategory: #DIMENSION
@Analytics.internalName: #LOCAL
@ObjectModel.representativeKey: 'Product'
define view entity ZI_ProductDim_L7
  as select from zotc_prod_l7
{
      @ObjectModel.text.element: [ 'ProductName' ]
  key product_id as Product,
      @Semantics.text: true
      name       as ProductName,
      category   as ProductCategory
}
