"! EML integration tests: run the whole stack (handlers -> legacy API -> credit check)
"! against test doubles of the tables. Nothing is committed; every test rolls back.
CLASS ltc_sales_order DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    CONSTANTS good_customer    TYPE zotc_order_l7-customer_id VALUE 'C100'.
    CONSTANTS blocked_customer TYPE zotc_order_l7-customer_id VALUE 'C900'.
    CONSTANTS product          TYPE zotc_item_l7-product_id VALUE 'P100'.

    CLASS-DATA environment TYPE REF TO if_osql_test_environment.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    METHODS deep_create_prices_items FOR TESTING.
    METHODS create_without_customer_fails FOR TESTING.
    METHODS bad_product_points_at_field FOR TESTING.
    METHODS release_within_credit_limit FOR TESTING.
    METHODS release_above_limit_blocks FOR TESTING.
    METHODS release_blocked_customer FOR TESTING.
    METHODS released_order_is_read_only FOR TESTING.
    METHODS cancel_sets_final_status FOR TESTING.
    METHODS read_by_association FOR TESTING.

    "! Creates an order with one item in a single (deep) EML request
    METHODS create_order
      IMPORTING
        customer      TYPE zotc_order_l7-customer_id DEFAULT good_customer
        quantity      TYPE zotc_item_l7-quantity DEFAULT 2
      RETURNING
        VALUE(result) TYPE zotc_order_l7-order_id.

    METHODS release
      IMPORTING
        order_id      TYPE zotc_order_l7-order_id
      RETURNING
        VALUE(result) TYPE zotc_status_l7.
ENDCLASS.


CLASS ltc_sales_order IMPLEMENTATION.

  METHOD class_setup.
    environment = cl_osql_test_environment=>create(
                    i_dependency_list = VALUE #( ( 'ZOTC_ORDER_L7' ) ( 'ZOTC_ITEM_L7' )
                                                 ( 'ZOTC_CUST_L7' ) ( 'ZOTC_PROD_L7' ) ) ).
  ENDMETHOD.


  METHOD class_teardown.
    environment->destroy( ).
  ENDMETHOD.


  METHOD setup.
    environment->clear_doubles( ).

    DATA customers TYPE STANDARD TABLE OF zotc_cust_l7 WITH EMPTY KEY.
    customers = VALUE #(
      ( customer_id = good_customer    name = 'Good Customer'    credit_limit = 1000 currency = 'EUR' )
      ( customer_id = blocked_customer name = 'Blocked Customer' credit_limit = 1000 currency = 'EUR'
        is_blocked = abap_true ) ).
    environment->insert_test_data( customers ).

    DATA products TYPE STANDARD TABLE OF zotc_prod_l7 WITH EMPTY KEY.
    products = VALUE #( ( product_id = product name = 'Widget' base_unit = 'ST' price = 100 currency = 'EUR' ) ).
    environment->insert_test_data( products ).

    ROLLBACK ENTITIES.
  ENDMETHOD.


  METHOD teardown.
    ROLLBACK ENTITIES.
  ENDMETHOD.


  METHOD create_order.
    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        CREATE FIELDS ( Customer CustomerReference )
        WITH VALUE #( ( %cid = 'ORDER' Customer = customer CustomerReference = 'UNIT TEST' ) )
        CREATE BY \_Items FIELDS ( Product Quantity )
        WITH VALUE #( ( %cid_ref = 'ORDER'
                        %target  = VALUE #( ( %cid = 'ITEM' Product = product Quantity = quantity ) ) ) )
      MAPPED DATA(mapped)
      FAILED DATA(failed).

    cl_abap_unit_assert=>assert_initial( act = failed msg = 'Order creation failed' ).
    result = mapped-salesorder[ 1 ]-SalesOrder.
  ENDMETHOD.


  METHOD release.
    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        EXECUTE release FROM VALUE #( ( SalesOrder = order_id ) )
      RESULT DATA(released)
      FAILED DATA(failed).

    cl_abap_unit_assert=>assert_initial( act = failed msg = 'Release failed' ).
    result = released[ 1 ]-%param-OverallStatus.
  ENDMETHOD.


  METHOD deep_create_prices_items.
    DATA(order_id) = create_order( quantity = 3 ).

    READ ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        FIELDS ( NetAmount Currency OverallStatus ) WITH VALUE #( ( SalesOrder = order_id ) )
      RESULT DATA(orders).

    DATA expected_amount TYPE zotc_order_l7-net_amount VALUE 300.
    DATA expected_currency TYPE zotc_order_l7-currency VALUE 'EUR'.
    cl_abap_unit_assert=>assert_equals( act = orders[ 1 ]-NetAmount exp = expected_amount ).
    cl_abap_unit_assert=>assert_equals( act = orders[ 1 ]-Currency exp = expected_currency ).
    cl_abap_unit_assert=>assert_equals( act = orders[ 1 ]-OverallStatus exp = zif_otc_constants_l7=>status-open ).
  ENDMETHOD.


  METHOD create_without_customer_fails.
    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        CREATE FIELDS ( CustomerReference ) WITH VALUE #( ( %cid = 'ORDER' CustomerReference = 'NO CUSTOMER' ) )
      FAILED DATA(failed)
      REPORTED DATA(reported).

    cl_abap_unit_assert=>assert_not_initial( failed-salesorder ).
    cl_abap_unit_assert=>assert_equals( act = reported-salesorder[ 1 ]-%element-Customer
                                        exp = if_abap_behv=>mk-on ).
  ENDMETHOD.


  METHOD bad_product_points_at_field.
    DATA(order_id) = create_order( ).

    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        CREATE BY \_Items FIELDS ( Product Quantity )
        WITH VALUE #( ( SalesOrder = order_id
                        %target    = VALUE #( ( %cid = 'BAD' Product = 'NOPE' Quantity = 1 ) ) ) )
      FAILED DATA(failed)
      REPORTED DATA(reported).

    cl_abap_unit_assert=>assert_not_initial( failed-salesorderitem ).
    cl_abap_unit_assert=>assert_equals( act = reported-salesorderitem[ 1 ]-%element-Product
                                        exp = if_abap_behv=>mk-on ).
  ENDMETHOD.


  METHOD release_within_credit_limit.
    cl_abap_unit_assert=>assert_equals( act = release( create_order( quantity = 2 ) )
                                        exp = zif_otc_constants_l7=>status-released ).
  ENDMETHOD.


  METHOD release_above_limit_blocks.
    " 20 x 100 EUR = 2000 EUR against a limit of 1000 EUR
    cl_abap_unit_assert=>assert_equals( act = release( create_order( quantity = 20 ) )
                                        exp = zif_otc_constants_l7=>status-credit_block ).
  ENDMETHOD.


  METHOD release_blocked_customer.
    cl_abap_unit_assert=>assert_equals( act = release( create_order( customer = blocked_customer ) )
                                        exp = zif_otc_constants_l7=>status-credit_block ).
  ENDMETHOD.


  METHOD released_order_is_read_only.
    DATA(order_id) = create_order( ).
    release( order_id ).

    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        UPDATE FIELDS ( CustomerReference ) WITH VALUE #( ( SalesOrder = order_id CustomerReference = 'TOO LATE' ) )
      FAILED DATA(failed).

    cl_abap_unit_assert=>assert_not_initial( act = failed-salesorder msg = 'Released orders must not change' ).
  ENDMETHOD.


  METHOD cancel_sets_final_status.
    DATA(order_id) = create_order( ).

    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        EXECUTE cancel FROM VALUE #( ( SalesOrder = order_id ) )
      RESULT DATA(cancelled)
      FAILED DATA(failed).

    cl_abap_unit_assert=>assert_initial( failed ).
    cl_abap_unit_assert=>assert_equals( act = cancelled[ 1 ]-%param-OverallStatus
                                        exp = zif_otc_constants_l7=>status-cancelled ).
  ENDMETHOD.


  METHOD read_by_association.
    DATA(order_id) = create_order( ).

    READ ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder BY \_Items
        ALL FIELDS WITH VALUE #( ( SalesOrder = order_id ) )
      RESULT DATA(items)
      LINK DATA(links).

    cl_abap_unit_assert=>assert_equals( act = lines( items ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = lines( links ) exp = 1 ).
    DATA expected_unit TYPE zotc_item_l7-unit VALUE 'ST'.
    cl_abap_unit_assert=>assert_equals( act = items[ 1 ]-Unit exp = expected_unit ).
  ENDMETHOD.

ENDCLASS.
