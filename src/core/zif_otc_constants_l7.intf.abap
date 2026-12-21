"! <p class="shorttext synchronized">Order-to-Cash - Constants</p>
INTERFACE zif_otc_constants_l7 PUBLIC.

  CONSTANTS message_class TYPE symsgid VALUE 'ZOTC_L7'.

  "! Fixed values of domain ZOTC_STATUS_L7
  CONSTANTS:
    BEGIN OF status,
      open         TYPE zotc_status_l7 VALUE 'O',
      released     TYPE zotc_status_l7 VALUE 'R',
      credit_block TYPE zotc_status_l7 VALUE 'B',
      cancelled    TYPE zotc_status_l7 VALUE 'X',
    END OF status.

  "! Item numbers advance in steps of 10, as in SAP SD (10, 20, 30, ...)
  CONSTANTS item_number_step TYPE i VALUE 10.

  "! First number handed out when no sales order exists yet
  CONSTANTS first_order_id TYPE zotc_order_l7-order_id VALUE '4000000001'.

ENDINTERFACE.
