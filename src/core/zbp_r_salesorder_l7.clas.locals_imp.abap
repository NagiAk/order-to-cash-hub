"! Turns the API's message table into RAP messages, pointing each one at the
"! field it is about so Fiori can highlight it
CLASS lcl_messages DEFINITION FINAL ABSTRACT.
  PUBLIC SECTION.
    CLASS-METHODS to_behv
      IMPORTING
        message       TYPE zcl_otc_order_api_l7=>ty_message
      RETURNING
        VALUE(result) TYPE REF TO if_abap_behv_message.

    CLASS-METHODS new
      IMPORTING
        msgno         TYPE symsgno
        severity      TYPE if_abap_behv_message=>t_severity DEFAULT if_abap_behv_message=>severity-error
        v1            TYPE csequence OPTIONAL
        v2            TYPE csequence OPTIONAL
        v3            TYPE csequence OPTIONAL
      RETURNING
        VALUE(result) TYPE REF TO if_abap_behv_message.

    CLASS-METHODS report_order
      IMPORTING
        messages TYPE zcl_otc_order_api_l7=>ty_messages
        cid      TYPE abp_behv_cid OPTIONAL
        order_id TYPE zotc_order_l7-order_id OPTIONAL
      CHANGING
        reported TYPE RESPONSE FOR REPORTED EARLY zr_salesorder_l7.

    CLASS-METHODS report_item
      IMPORTING
        messages TYPE zcl_otc_order_api_l7=>ty_messages
        cid      TYPE abp_behv_cid OPTIONAL
        order_id TYPE zotc_item_l7-order_id OPTIONAL
        item_no  TYPE zotc_item_l7-item_no OPTIONAL
      CHANGING
        reported TYPE RESPONSE FOR REPORTED EARLY zr_salesorder_l7.
ENDCLASS.


CLASS lcl_messages IMPLEMENTATION.

  METHOD to_behv.
    result = NEW zcx_otc_message_l7( msgno    = message-msgno
                                     severity = zcx_otc_message_l7=>severity_of( message-msgty )
                                     mv1      = message-msgv1
                                     mv2      = message-msgv2
                                     mv3      = message-msgv3
                                     mv4      = message-msgv4 ).
  ENDMETHOD.


  METHOD new.
    result = NEW zcx_otc_message_l7( msgno    = msgno
                                     severity = severity
                                     mv1      = CONV #( v1 )
                                     mv2      = CONV #( v2 )
                                     mv3      = CONV #( v3 ) ).
  ENDMETHOD.


  METHOD report_order.
    LOOP AT messages INTO DATA(message).
      APPEND VALUE #(
        %cid       = cid
        SalesOrder = order_id
        %msg       = to_behv( message )
        %element-Customer              = COND #( WHEN message-msgno = '001' OR message-msgno = '008'
                                                   OR message-msgno = '017'
                                                 THEN if_abap_behv=>mk-on )
        %element-RequestedDeliveryDate = COND #( WHEN message-msgno = '003' THEN if_abap_behv=>mk-on )
      ) TO reported-salesorder.
    ENDLOOP.
  ENDMETHOD.


  METHOD report_item.
    LOOP AT messages INTO DATA(message).
      APPEND VALUE #(
        %cid           = cid
        SalesOrder     = order_id
        SalesOrderItem = item_no
        %msg           = to_behv( message )
        %element-Product  = COND #( WHEN message-msgno = '006' OR message-msgno = '009'
                                      OR message-msgno = '019'
                                    THEN if_abap_behv=>mk-on )
        %element-Quantity = COND #( WHEN message-msgno = '007' THEN if_abap_behv=>mk-on )
      ) TO reported-salesorderitem.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.


CLASS lhc_salesorder DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR SalesOrder RESULT result.

    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR SalesOrder RESULT result.

    METHODS create FOR MODIFY
      IMPORTING entities FOR CREATE SalesOrder.

    METHODS update FOR MODIFY
      IMPORTING entities FOR UPDATE SalesOrder.

    METHODS delete FOR MODIFY
      IMPORTING keys FOR DELETE SalesOrder.

    METHODS read FOR READ
      IMPORTING keys FOR READ SalesOrder RESULT result.

    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK SalesOrder.

    METHODS rba_items FOR READ
      IMPORTING keys_rba FOR READ SalesOrder\_Items FULL result_requested RESULT result LINK association_links.

    METHODS cba_items FOR MODIFY
      IMPORTING entities_cba FOR CREATE SalesOrder\_Items.

    METHODS release FOR MODIFY
      IMPORTING keys FOR ACTION SalesOrder~release RESULT result.

    METHODS cancel FOR MODIFY
      IMPORTING keys FOR ACTION SalesOrder~cancel RESULT result.

    "! Same rule as the CDS field StatusCriticality (read bypasses the view)
    CLASS-METHODS criticality
      IMPORTING
        status        TYPE zotc_status_l7
      RETURNING
        VALUE(result) TYPE int1.
ENDCLASS.


CLASS lhc_salesorder IMPLEMENTATION.

  METHOD get_global_authorizations.
    " The trial has no authorization objects of ours. In a customer system this is
    " where AUTHORITY-CHECK OBJECT 'ZOTC_ORD' (activity 01/02/06) would go.
    result = VALUE #( %create         = if_abap_behv=>auth-allowed
                      %update         = if_abap_behv=>auth-allowed
                      %delete         = if_abap_behv=>auth-allowed
                      %action-release = if_abap_behv=>auth-allowed
                      %action-cancel  = if_abap_behv=>auth-allowed ).
  ENDMETHOD.


  METHOD get_instance_features.
    READ ENTITIES OF zr_salesorder_l7 IN LOCAL MODE
      ENTITY SalesOrder
        FIELDS ( OverallStatus ) WITH CORRESPONDING #( keys )
      RESULT DATA(orders)
      FAILED failed.

    result = VALUE #( FOR order IN orders
      LET editable   = zcl_otc_order_api_l7=>is_editable( order-OverallStatus )
          enabled    = if_abap_behv=>fc-o-enabled
          disabled   = if_abap_behv=>fc-o-disabled
          can_release = zcl_otc_order_api_l7=>is_transition_allowed(
                          from_status = order-OverallStatus
                          to_status   = zif_otc_constants_l7=>status-released )
          can_cancel  = zcl_otc_order_api_l7=>is_transition_allowed(
                          from_status = order-OverallStatus
                          to_status   = zif_otc_constants_l7=>status-cancelled )
      IN ( %tky            = order-%tky
           %update         = COND #( WHEN editable = abap_true THEN enabled ELSE disabled )
           %assoc-_Items   = COND #( WHEN editable = abap_true THEN enabled ELSE disabled )
           %delete         = COND #( WHEN order-OverallStatus = zif_otc_constants_l7=>status-released
                                     THEN disabled ELSE enabled )
           %action-release = COND #( WHEN can_release = abap_true THEN enabled ELSE disabled )
           %action-cancel  = COND #( WHEN can_cancel = abap_true THEN enabled ELSE disabled ) ) ).
  ENDMETHOD.


  METHOD create.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT entities INTO DATA(entity).
      api->create_order( EXPORTING order    = CORRESPONDING #( entity MAPPING FROM ENTITY )
                         IMPORTING order_id = DATA(order_id)
                                   messages = DATA(messages) ).

      lcl_messages=>report_order( EXPORTING messages = messages cid = entity-%cid
                                  CHANGING  reported = reported ).

      IF zcl_otc_order_api_l7=>has_errors( messages ).
        APPEND VALUE #( %cid = entity-%cid %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorder.
      ELSE.
        " Early numbering: the API hands out the final number right away
        INSERT VALUE #( %cid = entity-%cid SalesOrder = order_id ) INTO TABLE mapped-salesorder.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD update.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT entities INTO DATA(entity).
      " RAP %control flags become the API's BAPI-style change flags
      DATA(order_x) = VALUE zcl_otc_order_api_l7=>ty_order_x(
        customer_id        = xsdbool( entity-%control-Customer = if_abap_behv=>mk-on )
        customer_reference = xsdbool( entity-%control-CustomerReference = if_abap_behv=>mk-on )
        order_date         = xsdbool( entity-%control-OrderDate = if_abap_behv=>mk-on )
        requested_date     = xsdbool( entity-%control-RequestedDeliveryDate = if_abap_behv=>mk-on ) ).

      api->update_order( EXPORTING order    = CORRESPONDING #( entity MAPPING FROM ENTITY )
                                   order_x  = order_x
                         IMPORTING messages = DATA(messages) ).

      lcl_messages=>report_order( EXPORTING messages = messages order_id = entity-SalesOrder
                                  CHANGING  reported = reported ).
      IF zcl_otc_order_api_l7=>has_errors( messages ).
        APPEND VALUE #( %tky = entity-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorder.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD delete.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT keys INTO DATA(key).
      api->delete_order( EXPORTING order_id = key-SalesOrder
                         IMPORTING messages = DATA(messages) ).

      lcl_messages=>report_order( EXPORTING messages = messages order_id = key-SalesOrder
                                  CHANGING  reported = reported ).
      IF zcl_otc_order_api_l7=>has_errors( messages ).
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorder.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD read.
    " Read through the API so EML sees the transactional buffer, not just the database
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).
    DATA row LIKE LINE OF result.

    LOOP AT keys INTO DATA(key).
      api->read_order( EXPORTING order_id = key-SalesOrder
                       IMPORTING order    = DATA(order)
                                 found    = DATA(found) ).
      IF found = abap_false.
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-not_found ) TO failed-salesorder.
        CONTINUE.
      ENDIF.

      row = CORRESPONDING #( order MAPPING TO ENTITY ).
      row-StatusCriticality = criticality( order-status ).
      INSERT row INTO TABLE result.
    ENDLOOP.
  ENDMETHOD.


  METHOD lock.
    TRY.
        DATA(lock) = cl_abap_lock_object_factory=>get_instance( iv_name = 'EZOTC_ORDER_L7' ).
      CATCH cx_abap_lock_failure INTO DATA(lock_error).
        RAISE SHORTDUMP lock_error.
    ENDTRY.

    LOOP AT keys ASSIGNING FIELD-SYMBOL(<key>).
      TRY.
          lock->enqueue( it_parameter = VALUE #( ( name = 'ORDER_ID' value = REF #( <key>-SalesOrder ) ) ) ).
        CATCH cx_abap_foreign_lock INTO DATA(foreign_lock).
          APPEND VALUE #( %tky = <key>-%tky %fail-cause = if_abap_behv=>cause-locked ) TO failed-salesorder.
          APPEND VALUE #( %tky = <key>-%tky
                          %msg = lcl_messages=>new( msgno = '016'
                                                    v1    = |{ <key>-SalesOrder ALPHA = OUT }|
                                                    v2    = foreign_lock->user_name ) ) TO reported-salesorder.
        CATCH cx_abap_lock_failure INTO lock_error.
          RAISE SHORTDUMP lock_error.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.


  METHOD rba_items.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).
    DATA row LIKE LINE OF result.

    LOOP AT keys_rba INTO DATA(key).
      api->read_order( EXPORTING order_id = key-SalesOrder IMPORTING found = DATA(found) ).
      IF found = abap_false.
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-not_found ) TO failed-salesorder.
        CONTINUE.
      ENDIF.

      LOOP AT api->read_items( key-SalesOrder ) INTO DATA(item).
        INSERT VALUE #( source-%tky           = key-%tky
                        target-SalesOrder     = item-order_id
                        target-SalesOrderItem = item-item_no ) INTO TABLE association_links.
        IF result_requested = abap_true.
          row = CORRESPONDING #( item MAPPING TO ENTITY ).
          INSERT row INTO TABLE result.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.


  METHOD cba_items.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    " For %cid_ref to an order created in the same request the framework fills the key
    LOOP AT entities_cba INTO DATA(entity).
      LOOP AT entity-%target INTO DATA(target).
        DATA(item) = CORRESPONDING zotc_item_l7( target MAPPING FROM ENTITY ).
        item-order_id = entity-SalesOrder.

        api->create_item( EXPORTING item     = item
                          IMPORTING item_no  = DATA(item_no)
                                    messages = DATA(messages) ).

        lcl_messages=>report_item( EXPORTING messages = messages cid = target-%cid
                                   CHANGING  reported = reported ).
        IF zcl_otc_order_api_l7=>has_errors( messages ).
          APPEND VALUE #( %cid = target-%cid %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorderitem.
        ELSE.
          INSERT VALUE #( %cid           = target-%cid
                          SalesOrder     = entity-SalesOrder
                          SalesOrderItem = item_no ) INTO TABLE mapped-salesorderitem.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.


  METHOD release.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).
    DATA(credit_check) = NEW zcl_otc_credit_check_l7( ).

    READ ENTITIES OF zr_salesorder_l7 IN LOCAL MODE
      ENTITY SalesOrder
        ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(orders)
      FAILED failed.

    LOOP AT orders INTO DATA(order).
      DATA(order_text) = |{ order-SalesOrder ALPHA = OUT }|.

      IF lines( api->read_items( order-SalesOrder ) ) = 0.
        APPEND VALUE #( %tky = order-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorder.
        APPEND VALUE #( %tky = order-%tky
                        %msg = lcl_messages=>new( msgno = '010' v1 = order_text ) ) TO reported-salesorder.
        CONTINUE.
      ENDIF.

      " The credit check decides between Released and Credit Block
      DATA(check) = credit_check->check_order( CORRESPONDING #( order MAPPING FROM ENTITY ) ).
      DATA(new_status) = COND zotc_status_l7( WHEN check-approved = abap_true
                                              THEN zif_otc_constants_l7=>status-released
                                              ELSE zif_otc_constants_l7=>status-credit_block ).

      IF new_status <> order-OverallStatus.
        api->set_status( EXPORTING order_id = order-SalesOrder
                                   status   = new_status
                         IMPORTING messages = DATA(messages) ).
        lcl_messages=>report_order( EXPORTING messages = messages order_id = order-SalesOrder
                                    CHANGING  reported = reported ).
        IF zcl_otc_order_api_l7=>has_errors( messages ).
          APPEND VALUE #( %tky = order-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorder.
          CONTINUE.
        ENDIF.
      ENDIF.

      APPEND VALUE #(
        %tky = order-%tky
        %msg = COND #(
          WHEN check-approved = abap_true
            THEN lcl_messages=>new( msgno = '013' v1 = order_text
                                    severity = if_abap_behv_message=>severity-success )
          WHEN check-blocked = abap_true
            THEN lcl_messages=>new( msgno = '002' v1 = order-Customer v2 = order_text
                                    severity = if_abap_behv_message=>severity-warning )
          ELSE lcl_messages=>new( msgno = '014' v1 = order-Customer
                                  v2 = |{ check-excess CURRENCY = check-currency NUMBER = USER }|
                                  v3 = check-currency
                                  severity = if_abap_behv_message=>severity-warning ) )
      ) TO reported-salesorder.
    ENDLOOP.

    READ ENTITIES OF zr_salesorder_l7 IN LOCAL MODE
      ENTITY SalesOrder
        ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(updated).

    result = VALUE #( FOR row IN updated ( %tky = row-%tky %param = row ) ).
  ENDMETHOD.


  METHOD cancel.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT keys INTO DATA(key).
      api->set_status( EXPORTING order_id = key-SalesOrder
                                 status   = zif_otc_constants_l7=>status-cancelled
                       IMPORTING messages = DATA(messages) ).

      lcl_messages=>report_order( EXPORTING messages = messages order_id = key-SalesOrder
                                  CHANGING  reported = reported ).
      IF zcl_otc_order_api_l7=>has_errors( messages ).
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorder.
      ELSE.
        APPEND VALUE #( %tky = key-%tky
                        %msg = lcl_messages=>new( msgno    = '015'
                                                  v1       = |{ key-SalesOrder ALPHA = OUT }|
                                                  severity = if_abap_behv_message=>severity-success ) )
          TO reported-salesorder.
      ENDIF.
    ENDLOOP.

    READ ENTITIES OF zr_salesorder_l7 IN LOCAL MODE
      ENTITY SalesOrder
        ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(updated).

    result = VALUE #( FOR row IN updated ( %tky = row-%tky %param = row ) ).
  ENDMETHOD.


  METHOD criticality.
    result = SWITCH #( status
                       WHEN zif_otc_constants_l7=>status-released     THEN 3
                       WHEN zif_otc_constants_l7=>status-credit_block THEN 2
                       WHEN zif_otc_constants_l7=>status-cancelled    THEN 1
                       ELSE 0 ).
  ENDMETHOD.

ENDCLASS.


CLASS lhc_salesorderitem DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR SalesOrderItem RESULT result.

    METHODS update FOR MODIFY
      IMPORTING entities FOR UPDATE SalesOrderItem.

    METHODS delete FOR MODIFY
      IMPORTING keys FOR DELETE SalesOrderItem.

    METHODS read FOR READ
      IMPORTING keys FOR READ SalesOrderItem RESULT result.

    METHODS rba_salesorder FOR READ
      IMPORTING keys_rba FOR READ SalesOrderItem\_SalesOrder FULL result_requested RESULT result LINK association_links.
ENDCLASS.


CLASS lhc_salesorderitem IMPLEMENTATION.

  METHOD get_instance_features.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT keys INTO DATA(key).
      api->read_order( EXPORTING order_id = key-SalesOrder IMPORTING order = DATA(order) ).
      DATA(control) = COND #( WHEN zcl_otc_order_api_l7=>is_editable( order-status ) = abap_true
                              THEN if_abap_behv=>fc-o-enabled
                              ELSE if_abap_behv=>fc-o-disabled ).
      APPEND VALUE #( %tky = key-%tky %update = control %delete = control ) TO result.
    ENDLOOP.
  ENDMETHOD.


  METHOD update.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT entities INTO DATA(entity).
      DATA(item_x) = VALUE zcl_otc_order_api_l7=>ty_item_x(
        product_id = xsdbool( entity-%control-Product = if_abap_behv=>mk-on )
        quantity   = xsdbool( entity-%control-Quantity = if_abap_behv=>mk-on ) ).

      api->update_item( EXPORTING item     = CORRESPONDING #( entity MAPPING FROM ENTITY )
                                  item_x   = item_x
                        IMPORTING messages = DATA(messages) ).

      lcl_messages=>report_item( EXPORTING messages = messages
                                           order_id = entity-SalesOrder
                                           item_no  = entity-SalesOrderItem
                                 CHANGING  reported = reported ).
      IF zcl_otc_order_api_l7=>has_errors( messages ).
        APPEND VALUE #( %tky = entity-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorderitem.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD delete.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).

    LOOP AT keys INTO DATA(key).
      api->delete_item( EXPORTING order_id = key-SalesOrder
                                  item_no  = key-SalesOrderItem
                        IMPORTING messages = DATA(messages) ).

      lcl_messages=>report_item( EXPORTING messages = messages
                                           order_id = key-SalesOrder
                                           item_no  = key-SalesOrderItem
                                 CHANGING  reported = reported ).
      IF zcl_otc_order_api_l7=>has_errors( messages ).
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-salesorderitem.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD read.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).
    DATA row LIKE LINE OF result.

    LOOP AT keys INTO DATA(key).
      api->read_item( EXPORTING order_id = key-SalesOrder
                                item_no  = key-SalesOrderItem
                      IMPORTING item     = DATA(item)
                                found    = DATA(found) ).
      IF found = abap_false.
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-not_found ) TO failed-salesorderitem.
        CONTINUE.
      ENDIF.

      row = CORRESPONDING #( item MAPPING TO ENTITY ).
      INSERT row INTO TABLE result.
    ENDLOOP.
  ENDMETHOD.


  METHOD rba_salesorder.
    DATA(api) = zcl_otc_order_api_l7=>get_instance( ).
    DATA row LIKE LINE OF result.

    LOOP AT keys_rba INTO DATA(key).
      api->read_order( EXPORTING order_id = key-SalesOrder
                       IMPORTING order    = DATA(order)
                                 found    = DATA(found) ).
      IF found = abap_false.
        APPEND VALUE #( %tky = key-%tky %fail-cause = if_abap_behv=>cause-not_found ) TO failed-salesorderitem.
        CONTINUE.
      ENDIF.

      INSERT VALUE #( source-%tky       = key-%tky
                      target-SalesOrder = key-SalesOrder ) INTO TABLE association_links.

      IF result_requested = abap_true AND NOT line_exists( result[ SalesOrder = key-SalesOrder ] ).
        row = CORRESPONDING #( order MAPPING TO ENTITY ).
        INSERT row INTO TABLE result.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.


"! Late phase: hands the API's buffer to its own SAVE
CLASS lsc_zr_salesorder_l7 DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS finalize REDEFINITION.
    METHODS check_before_save REDEFINITION.
    METHODS save REDEFINITION.
    METHODS cleanup REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.
ENDCLASS.


CLASS lsc_zr_salesorder_l7 IMPLEMENTATION.

  METHOD finalize.
    " Totals, prices and numbers are already maintained by the API during the interaction phase
    RETURN.
  ENDMETHOD.


  METHOD check_before_save.
    DATA(messages) = zcl_otc_order_api_l7=>get_instance( )->check_before_save( ).

    LOOP AT messages INTO DATA(message) WHERE msgty = 'E'.
      IF NOT line_exists( failed-salesorder[ SalesOrder = message-order_id ] ).
        APPEND VALUE #( SalesOrder = message-order_id ) TO failed-salesorder.
      ENDIF.
      APPEND VALUE #( SalesOrder = message-order_id
                      %msg       = lcl_messages=>to_behv( message ) ) TO reported-salesorder.
    ENDLOOP.
  ENDMETHOD.


  METHOD save.
    zcl_otc_order_api_l7=>get_instance( )->save( ).
  ENDMETHOD.


  METHOD cleanup.
    zcl_otc_order_api_l7=>get_instance( )->initialize( ).
  ENDMETHOD.


  METHOD cleanup_finalize.
    zcl_otc_order_api_l7=>get_instance( )->initialize( ).
  ENDMETHOD.

ENDCLASS.
