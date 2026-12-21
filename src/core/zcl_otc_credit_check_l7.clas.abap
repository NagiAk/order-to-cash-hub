"! <p class="shorttext synchronized">Order-to-Cash - Credit Check</p>
"! Decides whether an order may be released or must go on credit hold.
"! Exposure = open value of the customer's released orders + the order being released.
"! Pure logic: the released-order volume is passed in, so the rule is unit-testable
"! without any database access.
CLASS zcl_otc_credit_check_l7 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_customer,
        customer_id  TYPE zotc_cust_l7-customer_id,
        credit_limit TYPE zotc_cust_l7-credit_limit,
        currency     TYPE zotc_cust_l7-currency,
        is_blocked   TYPE zotc_cust_l7-is_blocked,
      END OF ty_customer.

    TYPES:
      BEGIN OF ty_result,
        approved TYPE abap_bool,
        "! Set when the customer is blocked
        blocked  TYPE abap_bool,
        exposure TYPE zotc_order_l7-net_amount,
        "! Amount above the limit (0 when approved)
        excess   TYPE zotc_order_l7-net_amount,
        currency TYPE zotc_order_l7-currency,
      END OF ty_result.

    "! Pure rule
    METHODS evaluate
      IMPORTING
        customer        TYPE ty_customer
        open_exposure   TYPE zotc_order_l7-net_amount
        order_amount    TYPE zotc_order_l7-net_amount
      RETURNING
        VALUE(result)   TYPE ty_result.

    "! Reads customer master and released-order volume, then applies the rule
    METHODS check_order
      IMPORTING
        order         TYPE zotc_order_l7
      RETURNING
        VALUE(result) TYPE ty_result.
ENDCLASS.


CLASS zcl_otc_credit_check_l7 IMPLEMENTATION.

  METHOD evaluate.
    result-currency = customer-currency.
    result-exposure = open_exposure + order_amount.

    IF customer-is_blocked = abap_true.
      result-blocked  = abap_true.
      result-approved = abap_false.
      RETURN.
    ENDIF.

    " A limit of zero means "no credit agreed": every order needs a manual decision
    IF result-exposure > customer-credit_limit.
      result-excess   = result-exposure - customer-credit_limit.
      result-approved = abap_false.
    ELSE.
      result-approved = abap_true.
    ENDIF.
  ENDMETHOD.


  METHOD check_order.
    SELECT SINGLE customer_id, credit_limit, currency, is_blocked
      FROM zotc_cust_l7
      WHERE customer_id = @order-customer_id
      INTO @DATA(customer).
    IF sy-subrc <> 0.
      " Unknown customer: never approve
      result = VALUE #( approved = abap_false blocked = abap_true currency = order-currency ).
      RETURN.
    ENDIF.

    " Orders are kept in the customer's currency, so amounts can be summed directly
    SELECT SINGLE FROM zotc_order_l7
      FIELDS SUM( net_amount )
      WHERE customer_id = @order-customer_id
        AND status      = @zif_otc_constants_l7=>status-released
        AND order_id   <> @order-order_id
      INTO @DATA(released_volume).

    result = evaluate( customer      = CORRESPONDING #( customer )
                       open_exposure = CONV #( released_volume )
                       order_amount  = order-net_amount ).
  ENDMETHOD.

ENDCLASS.
