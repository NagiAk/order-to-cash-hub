"! Rule tests - no database involved
CLASS ltc_evaluate DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    DATA cut TYPE REF TO zcl_otc_credit_check_l7.

    METHODS setup.
    METHODS within_limit_is_approved FOR TESTING.
    METHODS exactly_at_limit_is_approved FOR TESTING.
    METHODS above_limit_reports_excess FOR TESTING.
    METHODS open_exposure_counts FOR TESTING.
    METHODS blocked_customer_is_held FOR TESTING.
ENDCLASS.


CLASS ltc_evaluate IMPLEMENTATION.

  METHOD setup.
    cut = NEW #( ).
  ENDMETHOD.


  METHOD within_limit_is_approved.
    DATA(result) = cut->evaluate( customer      = VALUE #( credit_limit = 1000 currency = 'EUR' )
                                  open_exposure = 0
                                  order_amount  = 400 ).
    cl_abap_unit_assert=>assert_true( result-approved ).
    cl_abap_unit_assert=>assert_initial( result-excess ).
  ENDMETHOD.


  METHOD exactly_at_limit_is_approved.
    DATA(result) = cut->evaluate( customer      = VALUE #( credit_limit = 1000 currency = 'EUR' )
                                  open_exposure = 600
                                  order_amount  = 400 ).
    cl_abap_unit_assert=>assert_true( result-approved ).
  ENDMETHOD.


  METHOD above_limit_reports_excess.
    DATA(result) = cut->evaluate( customer      = VALUE #( credit_limit = 1000 currency = 'EUR' )
                                  open_exposure = 0
                                  order_amount  = 1250 ).
    cl_abap_unit_assert=>assert_false( result-approved ).
    DATA expected_excess TYPE zotc_order_l7-net_amount VALUE 250.
    cl_abap_unit_assert=>assert_equals( act = result-excess exp = expected_excess ).
  ENDMETHOD.


  METHOD open_exposure_counts.
    DATA(result) = cut->evaluate( customer      = VALUE #( credit_limit = 1000 currency = 'EUR' )
                                  open_exposure = 900
                                  order_amount  = 200 ).
    cl_abap_unit_assert=>assert_false( result-approved ).
    DATA expected_exposure TYPE zotc_order_l7-net_amount VALUE 1100.
    cl_abap_unit_assert=>assert_equals( act = result-exposure exp = expected_exposure ).
  ENDMETHOD.


  METHOD blocked_customer_is_held.
    DATA(result) = cut->evaluate( customer      = VALUE #( credit_limit = 999999 currency = 'EUR' is_blocked = abap_true )
                                  open_exposure = 0
                                  order_amount  = 1 ).
    cl_abap_unit_assert=>assert_false( result-approved ).
    cl_abap_unit_assert=>assert_true( result-blocked ).
  ENDMETHOD.

ENDCLASS.


"! Database part - released volume of other orders, test doubles for the tables
CLASS ltc_check_order DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    CLASS-DATA environment TYPE REF TO if_osql_test_environment.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.

    METHODS only_released_orders_count FOR TESTING.
    METHODS unknown_customer_is_held FOR TESTING.
ENDCLASS.


CLASS ltc_check_order IMPLEMENTATION.

  METHOD class_setup.
    environment = cl_osql_test_environment=>create(
                    i_dependency_list = VALUE #( ( 'ZOTC_ORDER_L7' ) ( 'ZOTC_CUST_L7' ) ) ).
  ENDMETHOD.


  METHOD class_teardown.
    environment->destroy( ).
  ENDMETHOD.


  METHOD setup.
    environment->clear_doubles( ).

    DATA customers TYPE STANDARD TABLE OF zotc_cust_l7 WITH EMPTY KEY.
    customers = VALUE #( ( customer_id = 'C1' credit_limit = 1000 currency = 'EUR' ) ).
    environment->insert_test_data( customers ).

    DATA orders TYPE STANDARD TABLE OF zotc_order_l7 WITH EMPTY KEY.
    orders = VALUE #(
      ( order_id = '4000000001' customer_id = 'C1' status = zif_otc_constants_l7=>status-released  net_amount = 700 currency = 'EUR' )
      ( order_id = '4000000002' customer_id = 'C1' status = zif_otc_constants_l7=>status-open      net_amount = 900 currency = 'EUR' )
      ( order_id = '4000000003' customer_id = 'C1' status = zif_otc_constants_l7=>status-cancelled net_amount = 900 currency = 'EUR' ) ).
    environment->insert_test_data( orders ).
  ENDMETHOD.


  METHOD only_released_orders_count.
    DATA(result) = NEW zcl_otc_credit_check_l7( )->check_order(
                     VALUE #( order_id = '4000000009' customer_id = 'C1' net_amount = 200 currency = 'EUR' ) ).

    " 700 released + 200 new = 900, open and cancelled orders are ignored
    DATA expected_exposure TYPE zotc_order_l7-net_amount VALUE 900.
    cl_abap_unit_assert=>assert_equals( act = result-exposure exp = expected_exposure ).
    cl_abap_unit_assert=>assert_true( result-approved ).
  ENDMETHOD.


  METHOD unknown_customer_is_held.
    DATA(result) = NEW zcl_otc_credit_check_l7( )->check_order(
                     VALUE #( order_id = '4000000009' customer_id = 'XX' net_amount = 1 currency = 'EUR' ) ).
    cl_abap_unit_assert=>assert_false( result-approved ).
  ENDMETHOD.

ENDCLASS.
