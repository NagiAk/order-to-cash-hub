"! <p class="shorttext synchronized">Order-to-Cash - Sales Order API (legacy)</p>
"! Stand-in for an existing, pre-RAP sales order API (think BAPI_SALESORDER_*).
"! The unmanaged RAP business object ZR_SALESORDER_L7 wraps this class instead of
"! re-implementing it - the usual way to bring existing logic to Fiori.
"!
"! Legacy traits, kept on purpose:
"! <ul>
"!   <li>Own transactional buffer with an explicit SAVE / INITIALIZE cycle</li>
"!   <li>BAPI-style change flags (_X structures) for partial updates</li>
"!   <li>Message tables instead of exceptions</li>
"!   <li>Number assignment, pricing and totals inside the API</li>
"! </ul>
CLASS zcl_otc_order_api_l7 DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.
    TYPES ty_order    TYPE zotc_order_l7.
    TYPES ty_item     TYPE zotc_item_l7.
    TYPES ty_items    TYPE STANDARD TABLE OF ty_item WITH EMPTY KEY.
    TYPES ty_order_id TYPE zotc_order_l7-order_id.
    TYPES ty_item_no  TYPE zotc_item_l7-item_no.

    "! Change flags for update_order: only flagged fields are copied
    TYPES:
      BEGIN OF ty_order_x,
        customer_id        TYPE abap_boolean,
        customer_reference TYPE abap_boolean,
        order_date         TYPE abap_boolean,
        requested_date     TYPE abap_boolean,
      END OF ty_order_x.

    "! Change flags for update_item
    TYPES:
      BEGIN OF ty_item_x,
        product_id TYPE abap_boolean,
        quantity   TYPE abap_boolean,
      END OF ty_item_x.

    TYPES:
      BEGIN OF ty_message,
        order_id TYPE ty_order_id,
        item_no  TYPE ty_item_no,
        msgty    TYPE symsgty,
        msgno    TYPE symsgno,
        msgv1    TYPE symsgv,
        msgv2    TYPE symsgv,
        msgv3    TYPE symsgv,
        msgv4    TYPE symsgv,
      END OF ty_message,
      ty_messages TYPE STANDARD TABLE OF ty_message WITH EMPTY KEY.

    CLASS-METHODS get_instance
      RETURNING
        VALUE(result) TYPE REF TO zcl_otc_order_api_l7.

    "! Header and items may be changed while the order is open or on credit hold
    CLASS-METHODS is_editable
      IMPORTING
        status        TYPE zotc_status_l7
      RETURNING
        VALUE(result) TYPE abap_bool.

    CLASS-METHODS is_transition_allowed
      IMPORTING
        from_status   TYPE zotc_status_l7
        to_status     TYPE zotc_status_l7
      RETURNING
        VALUE(result) TYPE abap_bool.

    CLASS-METHODS has_errors
      IMPORTING
        messages      TYPE ty_messages
      RETURNING
        VALUE(result) TYPE abap_bool.

    METHODS create_order
      IMPORTING
        order    TYPE ty_order
      EXPORTING
        order_id TYPE ty_order_id
        messages TYPE ty_messages.

    METHODS update_order
      IMPORTING
        order    TYPE ty_order
        order_x  TYPE ty_order_x
      EXPORTING
        messages TYPE ty_messages.

    METHODS delete_order
      IMPORTING
        order_id TYPE ty_order_id
      EXPORTING
        messages TYPE ty_messages.

    METHODS set_status
      IMPORTING
        order_id TYPE ty_order_id
        status   TYPE zotc_status_l7
      EXPORTING
        messages TYPE ty_messages.

    METHODS create_item
      IMPORTING
        item     TYPE ty_item
      EXPORTING
        item_no  TYPE ty_item_no
        messages TYPE ty_messages.

    METHODS update_item
      IMPORTING
        item     TYPE ty_item
        item_x   TYPE ty_item_x
      EXPORTING
        messages TYPE ty_messages.

    METHODS delete_item
      IMPORTING
        order_id TYPE ty_order_id
        item_no  TYPE ty_item_no
      EXPORTING
        messages TYPE ty_messages.

    "! Current image of an order: buffer first, then database
    METHODS read_order
      IMPORTING
        order_id TYPE ty_order_id
      EXPORTING
        order    TYPE ty_order
        found    TYPE abap_bool.

    METHODS read_item
      IMPORTING
        order_id TYPE ty_order_id
        item_no  TYPE ty_item_no
      EXPORTING
        item     TYPE ty_item
        found    TYPE abap_bool.

    METHODS read_items
      IMPORTING
        order_id      TYPE ty_order_id
      RETURNING
        VALUE(result) TYPE ty_items.

    "! Final consistency check of all buffered changes
    METHODS check_before_save
      RETURNING
        VALUE(result) TYPE ty_messages.

    "! Writes the buffer to the database and clears it
    METHODS save.

    "! Discards all buffered changes
    METHODS initialize.

  PRIVATE SECTION.
    CONSTANTS:
      BEGIN OF change_mode,
        none   TYPE c LENGTH 1 VALUE space,
        create TYPE c LENGTH 1 VALUE 'C',
        update TYPE c LENGTH 1 VALUE 'U',
        delete TYPE c LENGTH 1 VALUE 'D',
      END OF change_mode.

    TYPES BEGIN OF ty_order_buffer.
    INCLUDE TYPE zotc_order_l7.
    TYPES change_mode TYPE c LENGTH 1.
    TYPES END OF ty_order_buffer.

    TYPES BEGIN OF ty_item_buffer.
    INCLUDE TYPE zotc_item_l7.
    TYPES change_mode TYPE c LENGTH 1.
    TYPES END OF ty_item_buffer.

    CLASS-DATA instance TYPE REF TO zcl_otc_order_api_l7.

    DATA orders           TYPE SORTED TABLE OF ty_order_buffer WITH UNIQUE KEY order_id.
    DATA items            TYPE SORTED TABLE OF ty_item_buffer WITH UNIQUE KEY order_id item_no.
    DATA items_loaded_for TYPE SORTED TABLE OF ty_order_id WITH UNIQUE KEY table_line.

    "! Buffered order row; unbound if the order does not exist or is deleted
    METHODS load_order
      IMPORTING
        order_id      TYPE ty_order_id
      RETURNING
        VALUE(result) TYPE REF TO ty_order_buffer.

    METHODS load_items
      IMPORTING
        order_id TYPE ty_order_id.

    METHODS next_order_id
      RETURNING
        VALUE(result) TYPE ty_order_id.

    METHODS check_header
      IMPORTING
        order         TYPE ty_order
      RETURNING
        VALUE(result) TYPE ty_messages.

    "! Determines unit, price and net amount from the product master
    METHODS price_item
      EXPORTING
        messages TYPE ty_messages
      CHANGING
        item     TYPE ty_item.

    METHODS recalculate_total
      IMPORTING
        order_id TYPE ty_order_id.

    METHODS touch
      CHANGING
        order TYPE ty_order_buffer.

    CLASS-METHODS msg
      IMPORTING
        msgno         TYPE symsgno
        msgty         TYPE symsgty DEFAULT 'E'
        order_id      TYPE ty_order_id OPTIONAL
        item_no       TYPE ty_item_no OPTIONAL
        v1            TYPE csequence OPTIONAL
        v2            TYPE csequence OPTIONAL
        v3            TYPE csequence OPTIONAL
        v4            TYPE csequence OPTIONAL
      RETURNING
        VALUE(result) TYPE ty_message.

    CLASS-METHODS id_text
      IMPORTING
        order_id      TYPE ty_order_id
      RETURNING
        VALUE(result) TYPE string.

ENDCLASS.


CLASS zcl_otc_order_api_l7 IMPLEMENTATION.

  METHOD get_instance.
    IF instance IS NOT BOUND.
      instance = NEW #( ).
    ENDIF.
    result = instance.
  ENDMETHOD.


  METHOD is_editable.
    result = xsdbool( status = zif_otc_constants_l7=>status-open
                   OR status = zif_otc_constants_l7=>status-credit_block ).
  ENDMETHOD.


  METHOD is_transition_allowed.
    " Open        -> Released | Credit Block | Cancelled
    " Credit Block -> Released | Cancelled   (release re-runs the credit check)
    " Released    -> Cancelled
    " Cancelled is final
    result = SWITCH #( from_status
      WHEN zif_otc_constants_l7=>status-open
        THEN xsdbool( to_status = zif_otc_constants_l7=>status-released
                   OR to_status = zif_otc_constants_l7=>status-credit_block
                   OR to_status = zif_otc_constants_l7=>status-cancelled )
      WHEN zif_otc_constants_l7=>status-credit_block
        THEN xsdbool( to_status = zif_otc_constants_l7=>status-released
                   OR to_status = zif_otc_constants_l7=>status-cancelled )
      WHEN zif_otc_constants_l7=>status-released
        THEN xsdbool( to_status = zif_otc_constants_l7=>status-cancelled )
      ELSE abap_false ).
  ENDMETHOD.


  METHOD has_errors.
    result = xsdbool( line_exists( messages[ msgty = 'E' ] ) ).
  ENDMETHOD.


  METHOD create_order.
    CLEAR: order_id, messages.

    DATA(new_order) = CORRESPONDING ty_order_buffer( order ).
    IF new_order-order_date IS INITIAL.
      new_order-order_date = cl_abap_context_info=>get_system_date( ).
    ENDIF.

    messages = check_header( CORRESPONDING #( new_order ) ).
    IF has_errors( messages ).
      RETURN.
    ENDIF.

    " The order is kept in the customer's currency; prices must match it
    SELECT SINGLE currency FROM zotc_cust_l7
      WHERE customer_id = @new_order-customer_id
      INTO @new_order-currency.

    new_order-order_id    = next_order_id( ).
    new_order-status      = zif_otc_constants_l7=>status-open.
    new_order-net_amount  = 0.
    new_order-created_by  = cl_abap_context_info=>get_user_technical_name( ).
    GET TIME STAMP FIELD new_order-created_at.
    touch( CHANGING order = new_order ).
    new_order-change_mode = change_mode-create.

    INSERT new_order INTO TABLE orders.
    " A new order has no persisted items, so there is nothing to load later
    INSERT new_order-order_id INTO TABLE items_loaded_for.

    order_id = new_order-order_id.
  ENDMETHOD.


  METHOD update_order.
    CLEAR messages.

    DATA(buffered) = load_order( order-order_id ).
    IF buffered IS NOT BOUND.
      APPEND msg( msgno = '004' order_id = order-order_id v1 = id_text( order-order_id ) ) TO messages.
      RETURN.
    ENDIF.
    IF NOT is_editable( buffered->status ).
      APPEND msg( msgno = '005' order_id = order-order_id
                  v1 = id_text( order-order_id ) v2 = buffered->status ) TO messages.
      RETURN.
    ENDIF.

    DATA(changed) = CORRESPONDING ty_order( buffered->* ).
    IF order_x-customer_id = abap_true.
      changed-customer_id = order-customer_id.
    ENDIF.
    IF order_x-customer_reference = abap_true.
      changed-customer_reference = order-customer_reference.
    ENDIF.
    IF order_x-order_date = abap_true.
      changed-order_date = order-order_date.
    ENDIF.
    IF order_x-requested_date = abap_true.
      changed-requested_date = order-requested_date.
    ENDIF.

    messages = check_header( changed ).

    IF order_x-customer_id = abap_true AND NOT has_errors( messages ).
      SELECT SINGLE currency FROM zotc_cust_l7
        WHERE customer_id = @changed-customer_id
        INTO @DATA(customer_currency).
      IF customer_currency <> changed-currency.
        APPEND msg( msgno = '008' order_id = order-order_id
                    v1 = changed-customer_id v2 = customer_currency v3 = changed-currency ) TO messages.
      ENDIF.
    ENDIF.

    IF has_errors( messages ).
      RETURN.
    ENDIF.

    buffered->* = CORRESPONDING #( BASE ( buffered->* ) changed ).
    touch( CHANGING order = buffered->* ).
  ENDMETHOD.


  METHOD delete_order.
    CLEAR messages.

    DATA(buffered) = load_order( order_id ).
    IF buffered IS NOT BOUND.
      APPEND msg( msgno = '004' order_id = order_id v1 = id_text( order_id ) ) TO messages.
      RETURN.
    ENDIF.
    IF buffered->status = zif_otc_constants_l7=>status-released.
      APPEND msg( msgno = '018' order_id = order_id v1 = id_text( order_id ) v2 = buffered->status ) TO messages.
      RETURN.
    ENDIF.

    load_items( order_id ).
    DATA(id) = order_id.

    IF buffered->change_mode = change_mode-create.
      DELETE orders WHERE order_id = id.
      DELETE items WHERE order_id = id.
    ELSE.
      buffered->change_mode = change_mode-delete.
      LOOP AT items ASSIGNING FIELD-SYMBOL(<item>) WHERE order_id = id.
        <item>-change_mode = change_mode-delete.
      ENDLOOP.
    ENDIF.
  ENDMETHOD.


  METHOD set_status.
    CLEAR messages.

    DATA(buffered) = load_order( order_id ).
    IF buffered IS NOT BOUND.
      APPEND msg( msgno = '004' order_id = order_id v1 = id_text( order_id ) ) TO messages.
      RETURN.
    ENDIF.
    IF NOT is_transition_allowed( from_status = buffered->status to_status = status ).
      APPEND msg( msgno = '012' order_id = order_id v1 = buffered->status v2 = status ) TO messages.
      RETURN.
    ENDIF.
    IF status = zif_otc_constants_l7=>status-released AND lines( read_items( order_id ) ) = 0.
      APPEND msg( msgno = '010' order_id = order_id v1 = id_text( order_id ) ) TO messages.
      RETURN.
    ENDIF.

    buffered->status = status.
    touch( CHANGING order = buffered->* ).
  ENDMETHOD.


  METHOD create_item.
    CLEAR: item_no, messages.

    DATA(order) = load_order( item-order_id ).
    IF order IS NOT BOUND.
      APPEND msg( msgno = '004' order_id = item-order_id v1 = id_text( item-order_id ) ) TO messages.
      RETURN.
    ENDIF.
    IF NOT is_editable( order->status ).
      APPEND msg( msgno = '005' order_id = item-order_id
                  v1 = id_text( item-order_id ) v2 = order->status ) TO messages.
      RETURN.
    ENDIF.

    load_items( item-order_id ).

    DATA(new_item) = item.
    new_item-currency = order->currency.
    price_item( IMPORTING messages = messages CHANGING item = new_item ).
    IF has_errors( messages ).
      RETURN.
    ENDIF.

    " Next free number, counting deleted items too so numbers are never reused
    DATA(id) = item-order_id.
    DATA last_item_no TYPE ty_item_no.
    LOOP AT items INTO DATA(existing) WHERE order_id = id.
      IF existing-item_no > last_item_no.
        last_item_no = existing-item_no.
      ENDIF.
    ENDLOOP.
    new_item-item_no = last_item_no + zif_otc_constants_l7=>item_number_step.

    DATA(buffered_item) = CORRESPONDING ty_item_buffer( new_item ).
    buffered_item-change_mode = change_mode-create.
    INSERT buffered_item INTO TABLE items.

    item_no = new_item-item_no.
    recalculate_total( item-order_id ).
  ENDMETHOD.


  METHOD update_item.
    CLEAR messages.

    DATA(order) = load_order( item-order_id ).
    IF order IS NOT BOUND.
      APPEND msg( msgno = '004' order_id = item-order_id v1 = id_text( item-order_id ) ) TO messages.
      RETURN.
    ENDIF.
    IF NOT is_editable( order->status ).
      APPEND msg( msgno = '005' order_id = item-order_id
                  v1 = id_text( item-order_id ) v2 = order->status ) TO messages.
      RETURN.
    ENDIF.

    load_items( item-order_id ).
    READ TABLE items REFERENCE INTO DATA(buffered)
      WITH TABLE KEY order_id = item-order_id item_no = item-item_no.
    IF sy-subrc <> 0 OR buffered->change_mode = change_mode-delete.
      APPEND msg( msgno = '011' order_id = item-order_id item_no = item-item_no
                  v1 = |{ item-item_no ALPHA = OUT }| v2 = id_text( item-order_id ) ) TO messages.
      RETURN.
    ENDIF.

    DATA(changed) = CORRESPONDING ty_item( buffered->* ).
    IF item_x-product_id = abap_true.
      changed-product_id = item-product_id.
    ENDIF.
    IF item_x-quantity = abap_true.
      changed-quantity = item-quantity.
    ENDIF.

    price_item( IMPORTING messages = messages CHANGING item = changed ).
    IF has_errors( messages ).
      RETURN.
    ENDIF.

    buffered->* = CORRESPONDING #( BASE ( buffered->* ) changed ).
    IF buffered->change_mode = change_mode-none.
      buffered->change_mode = change_mode-update.
    ENDIF.
    recalculate_total( item-order_id ).
  ENDMETHOD.


  METHOD delete_item.
    CLEAR messages.

    DATA(order) = load_order( order_id ).
    IF order IS NOT BOUND.
      APPEND msg( msgno = '004' order_id = order_id v1 = id_text( order_id ) ) TO messages.
      RETURN.
    ENDIF.
    IF NOT is_editable( order->status ).
      APPEND msg( msgno = '005' order_id = order_id v1 = id_text( order_id ) v2 = order->status ) TO messages.
      RETURN.
    ENDIF.

    load_items( order_id ).
    READ TABLE items REFERENCE INTO DATA(buffered)
      WITH TABLE KEY order_id = order_id item_no = item_no.
    IF sy-subrc <> 0 OR buffered->change_mode = change_mode-delete.
      APPEND msg( msgno = '011' order_id = order_id item_no = item_no
                  v1 = |{ item_no ALPHA = OUT }| v2 = id_text( order_id ) ) TO messages.
      RETURN.
    ENDIF.

    IF buffered->change_mode = change_mode-create.
      DELETE TABLE items WITH TABLE KEY order_id = order_id item_no = item_no.
    ELSE.
      buffered->change_mode = change_mode-delete.
    ENDIF.
    recalculate_total( order_id ).
  ENDMETHOD.


  METHOD read_order.
    CLEAR: order, found.
    DATA(buffered) = load_order( order_id ).
    IF buffered IS BOUND.
      order = CORRESPONDING #( buffered->* ).
      found = abap_true.
    ENDIF.
  ENDMETHOD.


  METHOD read_item.
    CLEAR: item, found.
    IF load_order( order_id ) IS NOT BOUND.
      RETURN.
    ENDIF.
    load_items( order_id ).
    READ TABLE items INTO DATA(buffered) WITH TABLE KEY order_id = order_id item_no = item_no.
    IF sy-subrc = 0 AND buffered-change_mode <> change_mode-delete.
      item  = CORRESPONDING #( buffered ).
      found = abap_true.
    ENDIF.
  ENDMETHOD.


  METHOD read_items.
    IF load_order( order_id ) IS NOT BOUND.
      RETURN.
    ENDIF.
    load_items( order_id ).

    DATA(id) = order_id.
    LOOP AT items INTO DATA(buffered) WHERE order_id = id AND change_mode <> change_mode-delete.
      APPEND CORRESPONDING ty_item( buffered ) TO result.
    ENDLOOP.
  ENDMETHOD.


  METHOD check_before_save.
    " Master data may have changed since the order was entered - check headers once more
    LOOP AT orders INTO DATA(buffered) WHERE change_mode = change_mode-create
                                          OR change_mode = change_mode-update.
      DATA(header_messages) = check_header( CORRESPONDING #( buffered ) ).
      LOOP AT header_messages INTO DATA(message).
        message-order_id = buffered-order_id.
        APPEND message TO result.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.


  METHOD save.
    LOOP AT orders INTO DATA(order) WHERE change_mode <> change_mode-none.
      DATA(db_order) = CORRESPONDING zotc_order_l7( order ).
      CASE order-change_mode.
        WHEN change_mode-create.
          INSERT zotc_order_l7 FROM @db_order.
        WHEN change_mode-update.
          UPDATE zotc_order_l7 FROM @db_order.
        WHEN change_mode-delete.
          DELETE FROM zotc_order_l7 WHERE order_id = @order-order_id.
          DELETE FROM zotc_item_l7 WHERE order_id = @order-order_id.
      ENDCASE.
    ENDLOOP.

    LOOP AT items INTO DATA(item) WHERE change_mode <> change_mode-none.
      DATA(db_item) = CORRESPONDING zotc_item_l7( item ).
      CASE item-change_mode.
        WHEN change_mode-create.
          INSERT zotc_item_l7 FROM @db_item.
        WHEN change_mode-update.
          UPDATE zotc_item_l7 FROM @db_item.
        WHEN change_mode-delete.
          DELETE FROM zotc_item_l7 WHERE order_id = @item-order_id AND item_no = @item-item_no.
      ENDCASE.
    ENDLOOP.

    initialize( ).
  ENDMETHOD.


  METHOD initialize.
    CLEAR: orders, items, items_loaded_for.
  ENDMETHOD.


  METHOD load_order.
    READ TABLE orders REFERENCE INTO result WITH TABLE KEY order_id = order_id.
    IF sy-subrc <> 0.
      SELECT SINGLE * FROM zotc_order_l7
        WHERE order_id = @order_id
        INTO @DATA(db_order).
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
      INSERT CORRESPONDING ty_order_buffer( db_order ) INTO TABLE orders REFERENCE INTO result.
    ENDIF.

    IF result->change_mode = change_mode-delete.
      CLEAR result.
    ENDIF.
  ENDMETHOD.


  METHOD load_items.
    IF line_exists( items_loaded_for[ table_line = order_id ] ).
      RETURN.
    ENDIF.

    SELECT * FROM zotc_item_l7
      WHERE order_id = @order_id
      INTO TABLE @DATA(db_items).

    LOOP AT db_items INTO DATA(db_item).
      " Rows already in the buffer are newer than the database - keep them
      INSERT CORRESPONDING ty_item_buffer( db_item ) INTO TABLE items.
    ENDLOOP.
    INSERT order_id INTO TABLE items_loaded_for.
  ENDMETHOD.


  METHOD next_order_id.
    " Legacy-style numbering (MAX + 1). Real systems use a number range object.
    SELECT SINGLE FROM zotc_order_l7
      FIELDS MAX( order_id )
      INTO @DATA(last_id).

    LOOP AT orders INTO DATA(buffered).
      IF buffered-order_id > last_id.
        last_id = buffered-order_id.
      ENDIF.
    ENDLOOP.

    result = COND #( WHEN last_id IS INITIAL THEN zif_otc_constants_l7=>first_order_id
                     ELSE last_id + 1 ).
  ENDMETHOD.


  METHOD check_header.
    IF order-customer_id IS INITIAL.
      APPEND msg( msgno = '017' order_id = order-order_id ) TO result.
    ELSE.
      SELECT SINGLE @abap_true FROM zotc_cust_l7
        WHERE customer_id = @order-customer_id
        INTO @DATA(customer_exists).
      IF customer_exists = abap_false.
        APPEND msg( msgno = '001' order_id = order-order_id v1 = order-customer_id ) TO result.
      ENDIF.
    ENDIF.

    IF order-requested_date IS NOT INITIAL AND order-requested_date < order-order_date.
      APPEND msg( msgno    = '003'
                  order_id = order-order_id
                  v1       = |{ order-requested_date DATE = ISO }|
                  v2       = |{ order-order_date DATE = ISO }| ) TO result.
    ENDIF.
  ENDMETHOD.


  METHOD price_item.
    CLEAR messages.

    IF item-product_id IS INITIAL.
      APPEND msg( msgno = '019' order_id = item-order_id item_no = item-item_no ) TO messages.
      RETURN.
    ENDIF.

    SELECT SINGLE base_unit, price, currency FROM zotc_prod_l7
      WHERE product_id = @item-product_id
      INTO @DATA(product).
    IF sy-subrc <> 0.
      APPEND msg( msgno = '006' order_id = item-order_id item_no = item-item_no v1 = item-product_id ) TO messages.
      RETURN.
    ENDIF.

    IF item-quantity <= 0.
      APPEND msg( msgno = '007' order_id = item-order_id item_no = item-item_no ) TO messages.
      RETURN.
    ENDIF.

    IF product-currency <> item-currency.
      APPEND msg( msgno = '009' order_id = item-order_id item_no = item-item_no
                  v1 = item-product_id v2 = product-currency v3 = item-currency ) TO messages.
      RETURN.
    ENDIF.

    " Items are always sold in the product's base unit
    item-unit       = product-base_unit.
    item-unit_price = product-price.
    item-net_amount = item-quantity * product-price.
  ENDMETHOD.


  METHOD recalculate_total.
    DATA(order) = load_order( order_id ).
    IF order IS NOT BOUND.
      RETURN.
    ENDIF.

    DATA(id) = order_id.
    DATA total TYPE zotc_order_l7-net_amount.
    LOOP AT items INTO DATA(item) WHERE order_id = id AND change_mode <> change_mode-delete.
      total += item-net_amount.
    ENDLOOP.

    order->net_amount = total.
    touch( CHANGING order = order->* ).
  ENDMETHOD.


  METHOD touch.
    order-last_changed_by = cl_abap_context_info=>get_user_technical_name( ).
    GET TIME STAMP FIELD order-last_changed_at.
    IF order-change_mode = change_mode-none.
      order-change_mode = change_mode-update.
    ENDIF.
  ENDMETHOD.


  METHOD msg.
    result = VALUE #( order_id = order_id
                      item_no  = item_no
                      msgty    = msgty
                      msgno    = msgno
                      msgv1    = v1
                      msgv2    = v2
                      msgv3    = v3
                      msgv4    = v4 ).
  ENDMETHOD.


  METHOD id_text.
    result = |{ order_id ALPHA = OUT }|.
  ENDMETHOD.

ENDCLASS.
