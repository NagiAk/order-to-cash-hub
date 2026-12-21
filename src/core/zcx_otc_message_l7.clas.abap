"! <p class="shorttext synchronized">Order-to-Cash - RAP Message</p>
"! Message object for RAP responses (%msg). Lets code outside a behavior handler
"! (e.g. a local helper class) turn the API's T100 messages into RAP messages.
CLASS zcx_otc_message_l7 DEFINITION
  PUBLIC
  INHERITING FROM cx_static_check
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_abap_behv_message.
    INTERFACES if_t100_message.
    INTERFACES if_t100_dyn_msg.

    DATA mv1 TYPE symsgv READ-ONLY.
    DATA mv2 TYPE symsgv READ-ONLY.
    DATA mv3 TYPE symsgv READ-ONLY.
    DATA mv4 TYPE symsgv READ-ONLY.

    "! @parameter msgno    | Message number in message class ZOTC_L7
    "! @parameter severity | RAP severity (error, warning, success, information)
    METHODS constructor
      IMPORTING
        msgno    TYPE symsgno
        severity TYPE if_abap_behv_message=>t_severity DEFAULT if_abap_behv_message=>severity-error
        mv1      TYPE symsgv OPTIONAL
        mv2      TYPE symsgv OPTIONAL
        mv3      TYPE symsgv OPTIONAL
        mv4      TYPE symsgv OPTIONAL
        previous LIKE previous OPTIONAL.

    "! Maps a T100 message type (E, W, S, I) to a RAP severity
    CLASS-METHODS severity_of
      IMPORTING
        msgty         TYPE symsgty
      RETURNING
        VALUE(result) TYPE if_abap_behv_message=>t_severity.

ENDCLASS.


CLASS zcx_otc_message_l7 IMPLEMENTATION.

  METHOD constructor ##ADT_SUPPRESS_GENERATION.
    super->constructor( previous = previous ).

    me->mv1 = mv1.
    me->mv2 = mv2.
    me->mv3 = mv3.
    me->mv4 = mv4.

    if_t100_message~t100key = VALUE #( msgid = zif_otc_constants_l7=>message_class
                                       msgno = msgno
                                       attr1 = 'MV1'
                                       attr2 = 'MV2'
                                       attr3 = 'MV3'
                                       attr4 = 'MV4' ).
    if_abap_behv_message~m_severity = severity.
  ENDMETHOD.


  METHOD severity_of.
    result = SWITCH #( msgty
                       WHEN 'E' OR 'A' OR 'X' THEN if_abap_behv_message=>severity-error
                       WHEN 'W'               THEN if_abap_behv_message=>severity-warning
                       WHEN 'S'               THEN if_abap_behv_message=>severity-success
                       ELSE                        if_abap_behv_message=>severity-information ).
  ENDMETHOD.

ENDCLASS.
