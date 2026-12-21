"! <p class="shorttext synchronized">Order-to-Cash - Analytics Setup (region access)</p>
"! Run with F9 <strong>after</strong> ZCL_OTC_DEMO_DATA_L7.
"! The access controls on the sales cube and the customer ranking only show the
"! sales regions assigned to the logged-on user in ZOTC_REGAUTH_L7. This class assigns
"! every region of the demo customers to you - except one, so that you can see the
"! access control at work. Set HIDDEN_REGION to space and run again to see everything.
CLASS zcl_otc_analytics_setup_l7 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.
    "! Region deliberately left out (Kleiner Laden KG, Leipzig). Space = grant all regions.
    CONSTANTS hidden_region TYPE zotc_regauth_l7-sales_region VALUE 'OST'.
ENDCLASS.


CLASS zcl_otc_analytics_setup_l7 IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    DATA(user) = CONV zotc_regauth_l7-user_name( cl_abap_context_info=>get_user_technical_name( ) ).

    SELECT DISTINCT sales_region
      FROM zotc_cust_l7
      WHERE sales_region <> @hidden_region
      ORDER BY sales_region
      INTO TABLE @DATA(regions).

    IF regions IS INITIAL.
      out->write( 'No customers found - run ZCL_OTC_DEMO_DATA_L7 first' ).
      RETURN.
    ENDIF.

    DATA assignments TYPE STANDARD TABLE OF zotc_regauth_l7 WITH EMPTY KEY.
    assignments = VALUE #( FOR region IN regions ( user_name = user sales_region = region-sales_region ) ).

    DELETE FROM zotc_regauth_l7 WHERE user_name = @user.
    INSERT zotc_regauth_l7 FROM TABLE @assignments.
    COMMIT WORK.

    out->write( |Sales regions assigned to { user }:| ).
    out->write( regions ).

    IF hidden_region IS NOT INITIAL.
      out->write( |Region { hidden_region } is NOT assigned on purpose: its customers are missing from | &&
                  |the revenue query and the customer ranking. Set HIDDEN_REGION to space to see everything.| ).
    ENDIF.
  ENDMETHOD.

ENDCLASS.
