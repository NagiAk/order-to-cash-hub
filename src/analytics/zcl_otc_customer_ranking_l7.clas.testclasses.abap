"! Runs the real SQLScript against test doubles of the order and customer tables
CLASS ltc_ranking DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    TYPES ty_ranking TYPE STANDARD TABLE OF zi_customerranking_l7 WITH EMPTY KEY.

    CLASS-DATA environment TYPE REF TO if_cds_test_environment.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.

    METHODS only_released_orders_count FOR TESTING.
    METHODS customers_are_ranked FOR TESTING.
    METHODS abc_classes_follow_pareto FOR TESTING.
    METHODS customer_without_revenue_is_c FOR TESTING.

    METHODS ranking
      RETURNING
        VALUE(result) TYPE ty_ranking.
ENDCLASS.


CLASS ltc_ranking IMPLEMENTATION.

  METHOD class_setup.
    environment = cl_cds_test_environment=>create( i_for_entity = 'ZI_CUSTOMERRANKING_L7' ).
  ENDMETHOD.


  METHOD class_teardown.
    environment->destroy( ).
  ENDMETHOD.


  METHOD setup.
    environment->clear_doubles( ).

    DATA customers TYPE STANDARD TABLE OF zotc_cust_l7 WITH EMPTY KEY.
    customers = VALUE #( currency = 'EUR'
      ( customer_id = 'C1' name = 'Big'    sales_region = 'NORD' )
      ( customer_id = 'C2' name = 'Medium' sales_region = 'SUED' )
      ( customer_id = 'C3' name = 'Small'  sales_region = 'SUED' )
      ( customer_id = 'C4' name = 'Silent' sales_region = 'OST' ) ).
    environment->insert_test_data( customers ).

    " Released: 800 / 150 / 50 = 80 % / 15 % / 5 %. Open and cancelled orders must be ignored.
    DATA orders TYPE STANDARD TABLE OF zotc_order_l7 WITH EMPTY KEY.
    orders = VALUE #( currency = 'EUR'
      ( order_id = '4000000001' customer_id = 'C1' status = 'R' net_amount = 500 )
      ( order_id = '4000000002' customer_id = 'C1' status = 'R' net_amount = 300 )
      ( order_id = '4000000003' customer_id = 'C2' status = 'R' net_amount = 150 )
      ( order_id = '4000000004' customer_id = 'C3' status = 'R' net_amount = 50 )
      ( order_id = '4000000005' customer_id = 'C3' status = 'O' net_amount = 9999 )
      ( order_id = '4000000006' customer_id = 'C4' status = 'X' net_amount = 9999 ) ).
    environment->insert_test_data( orders ).
  ENDMETHOD.


  METHOD ranking.
    SELECT * FROM zi_customerranking_l7 ORDER BY revenuerank INTO TABLE @result.
  ENDMETHOD.


  METHOD only_released_orders_count.
    DATA(ranking) = ranking( ).

    DATA expected_revenue TYPE zi_customerranking_l7-revenue VALUE 800.
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C1' ]-revenue exp = expected_revenue ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C1' ]-numberoforders exp = 2 ).
    expected_revenue = 50.
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C3' ]-revenue exp = expected_revenue ).
  ENDMETHOD.


  METHOD customers_are_ranked.
    DATA(ranking) = ranking( ).

    cl_abap_unit_assert=>assert_equals( act = lines( ranking ) exp = 4 ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C1' ]-revenuerank exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C2' ]-revenuerank exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C3' ]-revenuerank exp = 3 ).

    DATA expected_share TYPE zi_customerranking_l7-revenueshare VALUE '15.00'.
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C2' ]-revenueshare exp = expected_share ).
    DATA expected_cumulative TYPE zi_customerranking_l7-cumulativeshare VALUE '95.00'.
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C2' ]-cumulativeshare exp = expected_cumulative ).
  ENDMETHOD.


  METHOD abc_classes_follow_pareto.
    DATA(ranking) = ranking( ).

    " C1 starts at 0 % -> A, C2 starts at 80 % -> B, C3 starts at 95 % -> C
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C1' ]-abcclass exp = 'A' ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C2' ]-abcclass exp = 'B' ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C3' ]-abcclass exp = 'C' ).
  ENDMETHOD.


  METHOD customer_without_revenue_is_c.
    DATA(ranking) = ranking( ).

    cl_abap_unit_assert=>assert_initial( ranking[ customer = 'C4' ]-revenue ).
    cl_abap_unit_assert=>assert_equals( act = ranking[ customer = 'C4' ]-abcclass exp = 'C' ).
  ENDMETHOD.

ENDCLASS.


"! The cube's joins and derived time fields, against test doubles of its four tables.
"! WITH PRIVILEGED ACCESS skips the access control, which has its own setup class.
CLASS ltc_cube DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    CLASS-DATA environment TYPE REF TO if_cds_test_environment.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.

    METHODS revenue_by_region FOR TESTING.
    METHODS time_fields_are_derived FOR TESTING.
ENDCLASS.


CLASS ltc_cube IMPLEMENTATION.

  METHOD class_setup.
    environment = cl_cds_test_environment=>create( i_for_entity = 'ZI_SALESORDERITEMCUBE_L7' ).
  ENDMETHOD.


  METHOD class_teardown.
    environment->destroy( ).
  ENDMETHOD.


  METHOD setup.
    environment->clear_doubles( ).

    DATA customers TYPE STANDARD TABLE OF zotc_cust_l7 WITH EMPTY KEY.
    customers = VALUE #( currency = 'EUR'
      ( customer_id = 'C1' sales_region = 'NORD' country = 'DE' )
      ( customer_id = 'C2' sales_region = 'SUED' country = 'DE' ) ).
    environment->insert_test_data( customers ).

    DATA products TYPE STANDARD TABLE OF zotc_prod_l7 WITH EMPTY KEY.
    products = VALUE #( ( product_id = 'P1' category = 'Furniture' base_unit = 'ST' price = 10 currency = 'EUR' ) ).
    environment->insert_test_data( products ).

    DATA orders TYPE STANDARD TABLE OF zotc_order_l7 WITH EMPTY KEY.
    orders = VALUE #( status = 'R' currency = 'EUR'
      ( order_id = '4000000001' customer_id = 'C1' order_date = '20260815' )
      ( order_id = '4000000002' customer_id = 'C2' order_date = '20261103' ) ).
    environment->insert_test_data( orders ).

    DATA items TYPE STANDARD TABLE OF zotc_item_l7 WITH EMPTY KEY.
    items = VALUE #( product_id = 'P1' unit = 'ST' currency = 'EUR'
      ( order_id = '4000000001' item_no = '000010' quantity = 10 net_amount = 100 )
      ( order_id = '4000000001' item_no = '000020' quantity = 5  net_amount = 50 )
      ( order_id = '4000000002' item_no = '000010' quantity = 3  net_amount = 30 ) ).
    environment->insert_test_data( items ).
  ENDMETHOD.


  METHOD revenue_by_region.
    SELECT salesregion,
           SUM( netamount )             AS netamount,
           SUM( numberofitems )         AS items,
           COUNT( DISTINCT salesorder ) AS orders
      FROM zi_salesorderitemcube_l7
      WITH PRIVILEGED ACCESS
      GROUP BY salesregion
      ORDER BY salesregion
      INTO TABLE @DATA(result).

    cl_abap_unit_assert=>assert_equals( act = lines( result ) exp = 2 ).

    DATA expected_amount TYPE zotc_item_l7-net_amount VALUE 150.
    cl_abap_unit_assert=>assert_equals( act = result[ salesregion = 'NORD' ]-netamount exp = expected_amount ).
    cl_abap_unit_assert=>assert_equals( act = result[ salesregion = 'NORD' ]-items exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = result[ salesregion = 'NORD' ]-orders exp = 1 ).
    expected_amount = 30.
    cl_abap_unit_assert=>assert_equals( act = result[ salesregion = 'SUED' ]-netamount exp = expected_amount ).
  ENDMETHOD.


  METHOD time_fields_are_derived.
    SELECT SINGLE calendaryear, calendarmonth, yearmonth, calendarquarter, productcategory
      FROM zi_salesorderitemcube_l7
      WITH PRIVILEGED ACCESS
      WHERE salesorder = '4000000002'
      INTO @DATA(row).

    cl_abap_unit_assert=>assert_equals( act = CONV string( row-calendaryear )    exp = `2026` ).
    cl_abap_unit_assert=>assert_equals( act = CONV string( row-calendarmonth )   exp = `11` ).
    cl_abap_unit_assert=>assert_equals( act = CONV string( row-yearmonth )       exp = `202611` ).
    cl_abap_unit_assert=>assert_equals( act = CONV string( row-calendarquarter ) exp = `4` ).
    cl_abap_unit_assert=>assert_equals( act = CONV string( row-productcategory ) exp = `Furniture` ).
  ENDMETHOD.

ENDCLASS.
