"! <p class="shorttext synchronized">Order-to-Cash - Demo Data Generator</p>
"! Run with F9 in ADT. Resets the Order-to-Cash Hub tables and creates:
"! <ul>
"!   <li>customer and product master data (direct inserts - plain reference data)</li>
"!   <li>about a year of sales orders, created and released <strong>through the RAP BO</strong>,
"!       so numbering, pricing, totals and the credit check all run for real</li>
"! </ul>
"! A fixed random seed makes every run produce the same data set.
CLASS zcl_otc_demo_data_l7 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.
    CONSTANTS order_count TYPE i VALUE 60.
    CONSTANTS seed        TYPE i VALUE 4711.

    TYPES ty_products TYPE STANDARD TABLE OF zotc_prod_l7 WITH EMPTY KEY.
    TYPES ty_customers TYPE STANDARD TABLE OF zotc_cust_l7 WITH EMPTY KEY.

    METHODS reset.

    METHODS create_master_data
      EXPORTING
        customers TYPE ty_customers
        products  TYPE ty_products.

    METHODS create_orders
      IMPORTING
        customers     TYPE ty_customers
        products      TYPE ty_products
        out           TYPE REF TO if_oo_adt_classrun_out
      RETURNING
        VALUE(result) TYPE string_table.

    METHODS process_orders
      IMPORTING
        order_ids TYPE string_table
        out       TYPE REF TO if_oo_adt_classrun_out.

    METHODS random
      IMPORTING
        min           TYPE i
        max           TYPE i
      RETURNING
        VALUE(result) TYPE i.

    DATA random_generator TYPE REF TO cl_abap_random_int.
ENDCLASS.


CLASS zcl_otc_demo_data_l7 IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    random_generator = cl_abap_random_int=>create( seed = seed min = 0 max = 1000000 ).

    reset( ).
    create_master_data( IMPORTING customers = DATA(customers) products = DATA(products) ).
    out->write( |{ lines( customers ) } customers and { lines( products ) } products created| ).

    DATA(order_ids) = create_orders( customers = customers products = products out = out ).
    process_orders( order_ids = order_ids out = out ).

    SELECT status, COUNT( * ) AS orders, SUM( net_amount ) AS net_amount
      FROM zotc_order_l7
      GROUP BY status
      ORDER BY status
      INTO TABLE @DATA(summary).
    out->write( summary ).
  ENDMETHOD.


  METHOD reset.
    DELETE FROM zotc_item_l7.
    DELETE FROM zotc_order_l7.
    DELETE FROM zotc_cust_l7.
    DELETE FROM zotc_prod_l7.
    COMMIT WORK.
  ENDMETHOD.


  METHOD create_master_data.
    " Two customers are there to show the credit check: a small limit and a blocked account
    customers = VALUE #( currency = 'EUR'
      ( customer_id = 'C1000' name = 'Nordwind Handels GmbH'   city = 'Hamburg'   country = 'DE' sales_region = 'NORD' credit_limit = 250000 )
      ( customer_id = 'C1010' name = 'Alpenblick Sport AG'     city = 'Munich'    country = 'DE' sales_region = 'SUED' credit_limit = 150000 )
      ( customer_id = 'C1020' name = 'Rhein-Main Bürobedarf'   city = 'Frankfurt' country = 'DE' sales_region = 'WEST' credit_limit = 120000 )
      ( customer_id = 'C1030' name = 'Lumière Distribution SA' city = 'Lyon'      country = 'FR' sales_region = 'EU'   credit_limit = 200000 )
      ( customer_id = 'C1040' name = 'Polder Logistics BV'     city = 'Rotterdam' country = 'NL' sales_region = 'EU'   credit_limit = 180000 )
      ( customer_id = 'C1050' name = 'Iberia Retail SL'        city = 'Valencia'  country = 'ES' sales_region = 'EU'   credit_limit = 90000 )
      ( customer_id = 'C1060' name = 'Kleiner Laden KG'        city = 'Leipzig'   country = 'DE' sales_region = 'OST'  credit_limit = 8000 )
      ( customer_id = 'C1070' name = 'Insolvent Trading Ltd'   city = 'Vienna'    country = 'AT' sales_region = 'EU'   credit_limit = 50000
        is_blocked = abap_true ) ).
    INSERT zotc_cust_l7 FROM TABLE @customers.

    products = VALUE #( currency = 'EUR' base_unit = 'ST'
      ( product_id = 'P100' name = 'Office Chair Ergo'       category = 'Furniture'   price = '289.00' )
      ( product_id = 'P110' name = 'Standing Desk 160'       category = 'Furniture'   price = '649.00' )
      ( product_id = 'P120' name = 'Filing Cabinet'          category = 'Furniture'   price = '199.00' )
      ( product_id = 'P200' name = 'Notebook 14"'            category = 'IT Hardware' price = '1149.00' )
      ( product_id = 'P210' name = 'Monitor 27" 4K'          category = 'IT Hardware' price = '379.00' )
      ( product_id = 'P220' name = 'Docking Station'         category = 'IT Hardware' price = '189.00' )
      ( product_id = 'P230' name = 'Wireless Headset'        category = 'IT Hardware' price = '129.00' )
      ( product_id = 'P300' name = 'Printer Paper A4 (Box)'  category = 'Supplies'    price = '24.90' )
      ( product_id = 'P310' name = 'Toner Cartridge Black'   category = 'Supplies'    price = '79.00' )
      ( product_id = 'P320' name = 'Whiteboard Markers (12)' category = 'Supplies'    price = '14.50' ) ).
    INSERT zotc_prod_l7 FROM TABLE @products.
    COMMIT WORK.
  ENDMETHOD.


  METHOD create_orders.
    DATA orders TYPE TABLE FOR CREATE zr_salesorder_l7\\SalesOrder.
    DATA items  TYPE TABLE FOR CREATE zr_salesorder_l7\\SalesOrder\_Items.

    DATA(today) = cl_abap_context_info=>get_system_date( ).

    DO order_count TIMES.
      DATA(cid) = |ORDER{ sy-index }|.
      " Orders spread over the last 12 months, delivery requested 1-4 weeks later
      DATA(order_date) = CONV d( today - random( min = 0 max = 360 ) ).

      APPEND VALUE #( %cid                  = cid
                      Customer              = customers[ random( min = 1 max = lines( customers ) ) ]-customer_id
                      CustomerReference     = |PO-{ 20000 + sy-index }|
                      OrderDate             = order_date
                      RequestedDeliveryDate = CONV d( order_date + random( min = 7 max = 28 ) )
                      %control = VALUE #( Customer              = if_abap_behv=>mk-on
                                          CustomerReference     = if_abap_behv=>mk-on
                                          OrderDate             = if_abap_behv=>mk-on
                                          RequestedDeliveryDate = if_abap_behv=>mk-on ) ) TO orders.

      APPEND VALUE #( %cid_ref = cid ) TO items ASSIGNING FIELD-SYMBOL(<order_items>).
      DO random( min = 1 max = 4 ) TIMES.
        APPEND VALUE #( %cid     = |{ cid }-ITEM{ sy-index }|
                        Product  = products[ random( min = 1 max = lines( products ) ) ]-product_id
                        Quantity = random( min = 1 max = 25 )
                        %control = VALUE #( Product = if_abap_behv=>mk-on Quantity = if_abap_behv=>mk-on ) )
          TO <order_items>-%target.
      ENDDO.
    ENDDO.

    MODIFY ENTITIES OF zr_salesorder_l7
      ENTITY SalesOrder
        CREATE FROM orders
        CREATE BY \_Items FROM items
      MAPPED DATA(mapped)
      FAILED DATA(failed).

    COMMIT ENTITIES RESPONSE OF zr_salesorder_l7
      FAILED DATA(commit_failed).

    IF failed IS NOT INITIAL OR commit_failed IS NOT INITIAL.
      out->write( 'Some orders could not be created - check the master data' ).
    ENDIF.
    out->write( |{ lines( mapped-salesorder ) } sales orders created| ).

    result = VALUE #( FOR order IN mapped-salesorder ( CONV string( order-SalesOrder ) ) ).
  ENDMETHOD.


  METHOD process_orders.
    " One commit per order: the credit check looks at the released volume on the database,
    " so each release must be visible before the next one is checked
    DATA released TYPE i.
    DATA on_hold TYPE i.
    DATA cancelled TYPE i.

    LOOP AT order_ids INTO DATA(id).
      DATA(order_id) = CONV zotc_order_l7-order_id( id ).
      DATA(dice) = random( min = 1 max = 100 ).

      IF dice <= 75.
        MODIFY ENTITIES OF zr_salesorder_l7
          ENTITY SalesOrder
            EXECUTE release FROM VALUE #( ( SalesOrder = order_id ) )
          RESULT DATA(result).
        COMMIT ENTITIES.

        IF line_exists( result[ 1 ] ).
          IF result[ 1 ]-%param-OverallStatus = zif_otc_constants_l7=>status-released.
            released += 1.
          ELSE.
            on_hold += 1.
          ENDIF.
        ENDIF.
      ELSEIF dice <= 85.
        MODIFY ENTITIES OF zr_salesorder_l7
          ENTITY SalesOrder
            EXECUTE cancel FROM VALUE #( ( SalesOrder = order_id ) ).
        COMMIT ENTITIES.
        cancelled += 1.
      ENDIF.
      " the rest stays open
    ENDLOOP.

    out->write( |Released: { released }, credit hold: { on_hold }, cancelled: { cancelled }| ).
  ENDMETHOD.


  METHOD random.
    result = min + random_generator->get_next( ) MOD ( max - min + 1 ).
  ENDMETHOD.

ENDCLASS.
