"! Unit tests for the legacy order API - database access is redirected to test doubles
CLASS ltc_order_api DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    CONSTANTS customer      TYPE zotc_order_l7-customer_id VALUE 'C100'.
    CONSTANTS customer_usd  TYPE zotc_order_l7-customer_id VALUE 'C200'.
    CONSTANTS product       TYPE zotc_item_l7-product_id VALUE 'P100'.
    CONSTANTS product_usd   TYPE zotc_item_l7-product_id VALUE 'P200'.
    CONSTANTS existing_id   TYPE zotc_order_l7-order_id VALUE '4000000007'.

    CLASS-DATA environment TYPE REF TO if_osql_test_environment.

    DATA cut TYPE REF TO zcl_otc_order_api_l7.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.

    METHODS create_assigns_next_number FOR TESTING.
    METHODS create_takes_customer_currency FOR TESTING.
    METHODS create_rejects_unknown_cust FOR TESTING.
    METHODS create_rejects_date_order FOR TESTING.
    METHODS item_is_priced_from_product FOR TESTING.
    METHODS item_numbers_step_by_ten FOR TESTING.
    METHODS item_currency_must_match FOR TESTING.
    METHODS item_quantity_must_be_pos FOR TESTING.
    METHODS update_honours_change_flags FOR TESTING.
    METHODS delete_item_updates_total FOR TESTING.
    METHODS release_needs_items FOR TESTING.
    METHODS released_order_is_read_only FOR TESTING.
    METHODS released_order_not_deletable FOR TESTING.
    METHODS cancelled_is_final FOR TESTING.
    METHODS save_persists_buffer FOR TESTING.
    METHODS initialize_discards_buffer FOR TESTING.

    METHODS new_order
      RETURNING
        VALUE(result) TYPE zotc_order_l7-order_id.

    METHODS add_item
      IMPORTING
        order_id      TYPE zotc_order_l7-order_id
        product_id    TYPE zotc_item_l7-product_id DEFAULT product
        quantity      TYPE zotc_item_l7-quantity DEFAULT 2
      RETURNING
        VALUE(result) TYPE zotc_item_l7-item_no.

    METHODS assert_message
      IMPORTING
        messages TYPE zcl_otc_order_api_l7=>ty_messages
        msgno    TYPE symsgno.
ENDCLASS.


CLASS ltc_order_api IMPLEMENTATION.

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
      ( customer_id = customer     name = 'Test Customer EUR' credit_limit = 10000 currency = 'EUR' )
      ( customer_id = customer_usd name = 'Test Customer USD' credit_limit = 10000 currency = 'USD' ) ).
    environment->insert_test_data( customers ).

    DATA products TYPE STANDARD TABLE OF zotc_prod_l7 WITH EMPTY KEY.
    products = VALUE #(
      ( product_id = product     name = 'Widget'     base_unit = 'ST' price = '12.50' currency = 'EUR' )
      ( product_id = product_usd name = 'US Gadget'  base_unit = 'ST' price = '99.00' currency = 'USD' ) ).
    environment->insert_test_data( products ).

    DATA orders TYPE STANDARD TABLE OF zotc_order_l7 WITH EMPTY KEY.
    orders = VALUE #( ( order_id = existing_id customer_id = customer order_date = '20260101'
                        status = zif_otc_constants_l7=>status-open currency = 'EUR' ) ).
    environment->insert_test_data( orders ).

    cut = zcl_otc_order_api_l7=>get_instance( ).
    cut->initialize( ).
  ENDMETHOD.


  METHOD new_order.
    cut->create_order( EXPORTING order    = VALUE #( customer_id = customer order_date = '20260201' )
                       IMPORTING order_id = result
                                 messages = DATA(messages) ).
    cl_abap_unit_assert=>assert_initial( act = messages msg = 'Order should be created without messages' ).
  ENDMETHOD.


  METHOD add_item.
    cut->create_item( EXPORTING item     = VALUE #( order_id   = order_id
                                                    product_id = product_id
                                                    quantity   = quantity )
                      IMPORTING item_no  = result
                                messages = DATA(messages) ).
    cl_abap_unit_assert=>assert_initial( act = messages msg = 'Item should be created without messages' ).
  ENDMETHOD.


  METHOD assert_message.
    cl_abap_unit_assert=>assert_true(
      act = xsdbool( line_exists( messages[ msgno = msgno msgty = 'E' ] ) )
      msg = |Expected error message { msgno }| ).
  ENDMETHOD.


  METHOD create_assigns_next_number.
    DATA expected TYPE zotc_order_l7-order_id VALUE '4000000008'.
    cl_abap_unit_assert=>assert_equals( act = new_order( ) exp = expected ).

    " The second order counts the one still in the buffer
    expected = '4000000009'.
    cl_abap_unit_assert=>assert_equals( act = new_order( ) exp = expected ).
  ENDMETHOD.


  METHOD create_takes_customer_currency.
    cut->read_order( EXPORTING order_id = new_order( ) IMPORTING order = DATA(order) ).

    DATA expected_currency TYPE zotc_order_l7-currency VALUE 'EUR'.
    cl_abap_unit_assert=>assert_equals( act = order-currency exp = expected_currency ).
    cl_abap_unit_assert=>assert_equals( act = order-status exp = zif_otc_constants_l7=>status-open ).
  ENDMETHOD.


  METHOD create_rejects_unknown_cust.
    cut->create_order( EXPORTING order    = VALUE #( customer_id = 'NOPE' )
                       IMPORTING order_id = DATA(order_id)
                                 messages = DATA(messages) ).
    cl_abap_unit_assert=>assert_initial( order_id ).
    assert_message( messages = messages msgno = '001' ).
  ENDMETHOD.


  METHOD create_rejects_date_order.
    cut->create_order( EXPORTING order    = VALUE #( customer_id    = customer
                                                     order_date     = '20260301'
                                                     requested_date = '20260201' )
                       IMPORTING messages = DATA(messages) ).
    assert_message( messages = messages msgno = '003' ).
  ENDMETHOD.


  METHOD item_is_priced_from_product.
    DATA(order_id) = new_order( ).
    DATA(item_no) = add_item( order_id = order_id quantity = 4 ).

    cut->read_item( EXPORTING order_id = order_id item_no = item_no IMPORTING item = DATA(item) ).
    DATA expected_unit TYPE zotc_item_l7-unit VALUE 'ST'.
    DATA expected_price TYPE zotc_item_l7-unit_price VALUE '12.50'.
    DATA expected_net TYPE zotc_item_l7-net_amount VALUE '50.00'.
    cl_abap_unit_assert=>assert_equals( act = item-unit exp = expected_unit ).
    cl_abap_unit_assert=>assert_equals( act = item-unit_price exp = expected_price ).
    cl_abap_unit_assert=>assert_equals( act = item-net_amount exp = expected_net ).

    cut->read_order( EXPORTING order_id = order_id IMPORTING order = DATA(order) ).
    DATA expected_total TYPE zotc_order_l7-net_amount VALUE '50.00'.
    cl_abap_unit_assert=>assert_equals( act = order-net_amount exp = expected_total msg = 'Header total' ).
  ENDMETHOD.


  METHOD item_numbers_step_by_ten.
    DATA(order_id) = new_order( ).
    DATA expected TYPE zotc_item_l7-item_no VALUE '000010'.
    cl_abap_unit_assert=>assert_equals( act = add_item( order_id ) exp = expected ).
    expected = '000020'.
    cl_abap_unit_assert=>assert_equals( act = add_item( order_id ) exp = expected ).
  ENDMETHOD.


  METHOD item_currency_must_match.
    cut->create_item( EXPORTING item     = VALUE #( order_id = new_order( ) product_id = product_usd quantity = 1 )
                      IMPORTING messages = DATA(messages) ).
    assert_message( messages = messages msgno = '009' ).
  ENDMETHOD.


  METHOD item_quantity_must_be_pos.
    cut->create_item( EXPORTING item     = VALUE #( order_id = new_order( ) product_id = product quantity = 0 )
                      IMPORTING messages = DATA(messages) ).
    assert_message( messages = messages msgno = '007' ).
  ENDMETHOD.


  METHOD update_honours_change_flags.
    DATA(order_id) = new_order( ).

    " Only the reference is flagged - the blank customer must be ignored
    cut->update_order( EXPORTING order    = VALUE #( order_id = order_id customer_reference = 'PO-4711' )
                                 order_x  = VALUE #( customer_reference = abap_true )
                       IMPORTING messages = DATA(messages) ).
    cl_abap_unit_assert=>assert_initial( messages ).

    cut->read_order( EXPORTING order_id = order_id IMPORTING order = DATA(order) ).
    DATA expected_reference TYPE zotc_order_l7-customer_reference VALUE 'PO-4711'.
    cl_abap_unit_assert=>assert_equals( act = order-customer_reference exp = expected_reference ).
    cl_abap_unit_assert=>assert_equals( act = order-customer_id exp = customer ).

    " Switching to a customer in another currency is refused
    cut->update_order( EXPORTING order    = VALUE #( order_id = order_id customer_id = customer_usd )
                                 order_x  = VALUE #( customer_id = abap_true )
                       IMPORTING messages = messages ).
    assert_message( messages = messages msgno = '008' ).
  ENDMETHOD.


  METHOD delete_item_updates_total.
    DATA(order_id) = new_order( ).
    add_item( order_id = order_id quantity = 1 ).
    DATA(second) = add_item( order_id = order_id quantity = 2 ).

    cut->delete_item( EXPORTING order_id = order_id item_no = second IMPORTING messages = DATA(messages) ).
    cl_abap_unit_assert=>assert_initial( messages ).

    cut->read_order( EXPORTING order_id = order_id IMPORTING order = DATA(order) ).
    DATA expected_total TYPE zotc_order_l7-net_amount VALUE '12.50'.
    cl_abap_unit_assert=>assert_equals( act = order-net_amount exp = expected_total ).
    cl_abap_unit_assert=>assert_equals( act = lines( cut->read_items( order_id ) ) exp = 1 ).
  ENDMETHOD.


  METHOD release_needs_items.
    DATA(order_id) = new_order( ).
    cut->set_status( EXPORTING order_id = order_id status = zif_otc_constants_l7=>status-released
                     IMPORTING messages = DATA(messages) ).
    assert_message( messages = messages msgno = '010' ).

    add_item( order_id ).
    cut->set_status( EXPORTING order_id = order_id status = zif_otc_constants_l7=>status-released
                     IMPORTING messages = messages ).
    cl_abap_unit_assert=>assert_initial( messages ).
  ENDMETHOD.


  METHOD released_order_is_read_only.
    DATA(order_id) = new_order( ).
    add_item( order_id ).
    cut->set_status( order_id = order_id status = zif_otc_constants_l7=>status-released ).

    cut->create_item( EXPORTING item     = VALUE #( order_id = order_id product_id = product quantity = 1 )
                      IMPORTING messages = DATA(messages) ).
    assert_message( messages = messages msgno = '005' ).
  ENDMETHOD.


  METHOD released_order_not_deletable.
    DATA(order_id) = new_order( ).
    add_item( order_id ).
    cut->set_status( order_id = order_id status = zif_otc_constants_l7=>status-released ).

    cut->delete_order( EXPORTING order_id = order_id IMPORTING messages = DATA(messages) ).
    assert_message( messages = messages msgno = '018' ).
  ENDMETHOD.


  METHOD cancelled_is_final.
    cl_abap_unit_assert=>assert_false( zcl_otc_order_api_l7=>is_transition_allowed(
                                         from_status = zif_otc_constants_l7=>status-cancelled
                                         to_status   = zif_otc_constants_l7=>status-open ) ).
    cl_abap_unit_assert=>assert_true( zcl_otc_order_api_l7=>is_transition_allowed(
                                        from_status = zif_otc_constants_l7=>status-credit_block
                                        to_status   = zif_otc_constants_l7=>status-released ) ).
    cl_abap_unit_assert=>assert_false( zcl_otc_order_api_l7=>is_transition_allowed(
                                         from_status = zif_otc_constants_l7=>status-released
                                         to_status   = zif_otc_constants_l7=>status-credit_block ) ).
  ENDMETHOD.


  METHOD save_persists_buffer.
    DATA(order_id) = new_order( ).
    add_item( order_id ).
    cut->delete_order( existing_id ).

    cut->save( ).

    SELECT SINGLE net_amount FROM zotc_order_l7 WHERE order_id = @order_id INTO @DATA(net_amount).
    cl_abap_unit_assert=>assert_subrc( exp = 0 msg = 'New order must be on the database' ).
    DATA expected_total TYPE zotc_order_l7-net_amount VALUE '25.00'.
    cl_abap_unit_assert=>assert_equals( act = net_amount exp = expected_total ).

    SELECT COUNT(*) FROM zotc_item_l7 WHERE order_id = @order_id INTO @DATA(item_count).
    cl_abap_unit_assert=>assert_equals( act = item_count exp = 1 ).

    SELECT COUNT(*) FROM zotc_order_l7 WHERE order_id = @existing_id INTO @DATA(deleted_count).
    cl_abap_unit_assert=>assert_equals( act = deleted_count exp = 0 msg = 'Deleted order must be gone' ).
  ENDMETHOD.


  METHOD initialize_discards_buffer.
    DATA(order_id) = new_order( ).
    cut->initialize( ).

    cut->read_order( EXPORTING order_id = order_id IMPORTING found = DATA(found) ).
    cl_abap_unit_assert=>assert_false( found ).
  ENDMETHOD.

ENDCLASS.
