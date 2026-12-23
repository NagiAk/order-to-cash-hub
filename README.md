# Order-to-Cash Hub: SAP RAP / ABAP Cloud

![ABAP Cloud](https://img.shields.io/badge/ABAP-Cloud%20(Tier%201)-0FAAFF)
![RAP](https://img.shields.io/badge/RAP-unmanaged-1B5E8C)
![Analytics](https://img.shields.io/badge/CDS-cube%20%2B%20query%20%2B%20AMDP-8E44AD)
![OData](https://img.shields.io/badge/OData-V4-6C3483)
![UI](https://img.shields.io/badge/UI-Fiori%20Elements-F0AB00)
![Tests](https://img.shields.io/badge/ABAP%20Unit-38%20tests-2E7D32)
![Target](https://img.shields.io/badge/target-SAP%20BTP%20ABAP%20Environment-0070F2)

A sales-order hub covering the **order-to-cash** process: order entry, pricing, credit check and release.
It is built as an **unmanaged RAP business object that wraps an existing, pre-RAP order API**. This is the
"wrap, don't rewrite" pattern that real S/4HANA projects use to bring existing logic to Fiori and OData.

The project is delivered in three phases. Each phase adds a different part of the ABAP Cloud toolset:

| Phase | Theme | Content | Status |
|-------|-------|---------|--------|
| **1** | **Core** | Unmanaged RAP BO over a legacy API, credit check, Fiori Elements app, ABAP Unit | Done |
| **2** | **Analytics** | CDS analytical cube and query, AMDP table function (ABC ranking), row-level access control (DCL) | Done |
| 3 | Integration | Outbound HTTP, application jobs, RAP business events, custom entity, OData V4 Web API | planned |

All code uses the **ABAP Cloud** language version (released APIs only) and targets the
**SAP BTP ABAP Environment**, including the free trial.

---

## Contents

- [Business scenario](#business-scenario)
- [Feature overview](#feature-overview)
- [Architecture](#architecture)
- [Data model](#data-model)
- [Order lifecycle](#order-lifecycle)
- [Business rules](#business-rules)
- [Analytics (Phase 2)](#analytics-phase-2)
- [Repository layout](#repository-layout)
- [Installation on the BTP trial](#installation-on-the-btp-trial)
- [Running the tests](#running-the-tests)
- [Design decisions](#design-decisions)
- [Limitations and roadmap](#limitations-and-roadmap)

---

## Business scenario

| Role | What they do |
|------|--------------|
| **Sales clerk** | Enters a sales order for a customer, adds products and quantities, sets a requested delivery date |
| **System** | Assigns the order number, takes the currency from the customer, prices each item from the product master, keeps the order total up to date |
| **Credit control** | On release, compares the customer's exposure (all released orders plus this one) against the credit limit. Orders above the limit, or for blocked customers, go to **Credit Block** instead of **Released**. |

## Feature overview

**Unmanaged RAP business object**
- `SalesOrder` → `SalesOrderItem` composition, **no draft**: every request goes straight to the API buffer
- Every operation (create, update, delete, read, create-by-association, read-by-association, lock and the actions)
  is **delegated to the legacy API** `ZCL_OTC_ORDER_API_L7`
- RAP `%control` flags are translated into the API's **BAPI-style `_X` change structures**
- The API's **T100 message tables** are turned into RAP messages and bound to the field they are about
  (`%element`), so Fiori highlights the right input
- **Early numbering in the create handler**: the API hands out the final order and item numbers
- **Pessimistic locking** with the lock object `EZOTC_ORDER_L7` (`cl_abap_lock_object_factory`), plus
  **optimistic locking** with an ETag on `LastChangedAt`
- **Saver class** that maps the RAP late phase onto the API: `check_before_save` → `save` → `cleanup`
- **Actions** `release` (runs the credit check) and `cancel`, with **instance feature control**
- Global authorization handler, ready for an authorization object

**"Legacy" API** (`ZCL_OTC_ORDER_API_L7`), written in the style of a classic BAPI on purpose
- Its own transactional buffer with change modes (create, update, delete) and an explicit `SAVE` / `INITIALIZE`
- Number assignment, pricing from the product master and recalculation of the order total
- Header checks (customer, dates, currency) and the status transition rules
- Returns message tables and raises no exceptions, like the APIs you meet in real systems

**Credit check** (`ZCL_OTC_CREDIT_CHECK_L7`)
- A pure rule (`evaluate`), separate from data access (`check_order`), so it can be tested without a database

**UI**
- Fiori Elements List Report / Object Page from metadata extensions
- Value helps for customer, product and status. Status texts come from the domain fixed values.
- Status shown with criticality colours, and header KPIs for status and net value

**Quality**
- **38 ABAP Unit tests** across 6 test classes: API tests and credit-check data tests with SQL test doubles,
  pure rule tests, EML integration tests through the whole stack, and CDS test doubles for the cube and the AMDP
- Demo data generator (`F9`) that creates about a year of orders **through the BO itself**

> 📸 **Screenshots**: add your own to `docs/screenshots/` after installation (List Report, Object Page,
> a credit-block warning, a field-level error).

---

## Architecture

```mermaid
flowchart TB
    subgraph UI["Fiori Elements (List Report / Object Page)"]
        FE[Browser]
    end

    subgraph Service["Business Service"]
        SRVB["ZUI_SALESORDER_O4_L7<br/>Service Binding · OData V4 UI"]
        SRVD["ZUI_SALESORDER_L7<br/>Service Definition"]
    end

    subgraph Projection["Projection layer (C_)"]
        C1["ZC_SalesOrder_L7 / ZC_SalesOrderItem_L7<br/>projection views + BDEF"]
        MDE["Metadata extensions<br/>@UI annotations"]
    end

    subgraph BO["Business Object layer (R_)"]
        R1["ZR_SalesOrder_L7 (root)<br/>ZR_SalesOrderItem_L7 (child)"]
        BDEF["ZR_SALESORDER_L7<br/>Behavior definition · unmanaged"]
        BP["ZBP_R_SALESORDER_L7<br/>Handlers + saver"]
    end

    subgraph Legacy["Existing logic (wrapped, not rewritten)"]
        API["ZCL_OTC_ORDER_API_L7<br/>buffer · numbering · pricing · checks"]
        CC[ZCL_OTC_CREDIT_CHECK_L7]
    end

    subgraph DB["Persistence"]
        T1[(ZOTC_ORDER_L7 / ZOTC_ITEM_L7)]
        T2[(ZOTC_CUST_L7 / ZOTC_PROD_L7)]
        LCK{{EZOTC_ORDER_L7<br/>lock object}}
    end

    FE -->|OData V4| SRVB --> SRVD --> C1
    MDE -.annotates.-> C1
    C1 --> R1
    BDEF -.defines.-> R1
    BP -.implements.-> BDEF
    BP -->|create / update / delete / read| API
    BP -->|release| CC
    BP --> LCK
    API --> T1
    API --> T2
    CC --> T1 & T2
    R1 -.list reports read via CDS.-> T1
```

| Prefix | Layer | Purpose |
|--------|-------|---------|
| `ZR_` | Business object | Transactional root/child views that carry the behavior |
| `ZC_` | Consumption / projection | Service-specific projection, search, value helps, text elements |
| `ZI_` | Interface | Reusable master data views (customer, product, status value help) |
| `ZUI_` | Service | UI service definition and binding |

All objects end with the suffix **`_L7`**, because the BTP trial is a single system shared by all trial users
(see [Installation](#installation-on-the-btp-trial)).

See [docs/architecture.md](docs/architecture.md) for the request flows, the transactional buffer and the testing strategy.

## Data model

```mermaid
erDiagram
    ZOTC_ORDER_L7 ||--o{ ZOTC_ITEM_L7 : "composition _Items"
    ZOTC_ORDER_L7 }o--|| ZOTC_CUST_L7 : "_Customer"
    ZOTC_ITEM_L7 }o--|| ZOTC_PROD_L7 : "_Product"

    ZOTC_ORDER_L7 {
        NUMC10 order_id PK "4000000001..."
        CHAR10 customer_id FK
        CHAR35 customer_reference "customer PO number"
        DATS order_date
        DATS requested_date
        CHAR1 status "O R B X"
        CURR net_amount "sum of items"
        CUKY currency "from customer"
    }
    ZOTC_ITEM_L7 {
        NUMC10 order_id PK
        NUMC6 item_no PK "10, 20, 30..."
        CHAR10 product_id FK
        QUAN quantity
        UNIT unit "product base unit"
        CURR unit_price "from product"
        CURR net_amount
        CUKY currency
    }
    ZOTC_CUST_L7 {
        CHAR10 customer_id PK
        CHAR80 name
        CHAR3 country
        CHAR4 sales_region
        CURR credit_limit
        CUKY currency
        BOOL is_blocked
    }
    ZOTC_PROD_L7 {
        CHAR10 product_id PK
        CHAR80 name
        CHAR20 category
        UNIT base_unit
        CURR price
        CUKY currency
    }
```

The order and item tables use **semantic keys** (order number, item number) instead of UUIDs, as the
legacy API does. Admin fields (`created_by/at`, `last_changed_by/at`) are maintained by the API.

## Order lifecycle

```mermaid
stateDiagram-v2
    [*] --> Open : create
    Open --> Released : release<br/>(credit check OK)
    Open --> CreditBlock : release<br/>(limit exceeded / customer blocked)
    CreditBlock --> Released : release<br/>(credit check OK now)
    Open --> Cancelled : cancel
    CreditBlock --> Cancelled : cancel
    Released --> Cancelled : cancel
    Cancelled --> [*]

    note right of Open : Open and Credit Block orders<br/>can still be edited
```

The transitions are defined once in `ZCL_OTC_ORDER_API_L7=>is_transition_allowed`. Instance feature control
uses the same method, so the buttons the UI shows and the rules the API enforces cannot drift apart.

## Business rules

| # | Rule | Where | Message |
|---|------|-------|---------|
| 1 | Customer is mandatory and must exist | API `check_header` | ZOTC_L7/017, 001 |
| 2 | Requested delivery date not before order date | API `check_header` | 003 |
| 3 | Order currency = customer currency; customer change to a different currency is refused | API | 008 |
| 4 | Product is mandatory and must exist; quantity > 0 | API `price_item` | 019, 006, 007 |
| 5 | Product price must be in the order currency | API `price_item` | 009 |
| 6 | Unit, price and amount come from the product master (read-only in the UI) | API `price_item` | |
| 7 | Items are numbered 10, 20, 30 …; numbers are never reused | API `create_item` | |
| 8 | Only Open / Credit Block orders can be changed | API + feature control | 005 |
| 9 | Released orders cannot be deleted, only cancelled | API + feature control | 018 |
| 10 | Release needs at least one item | API + `release` action | 010 |
| 11 | Exposure (released orders + this order) must not exceed the credit limit | Credit check | 014 (warning) |
| 12 | Orders of blocked customers always go to Credit Block | Credit check | 002 (warning) |
| 13 | Concurrent changes are blocked by an enqueue lock | `lock` handler | 016 |

## Analytics (Phase 2)

The order data from Phase 1 feeds an analytical model in the sub-package `ZOTC_L7_ANALYTICS`.

```mermaid
flowchart LR
    subgraph Tables
        I[(ZOTC_ITEM_L7)]
        O[(ZOTC_ORDER_L7)]
        C[(ZOTC_CUST_L7)]
        P[(ZOTC_PROD_L7)]
        A[(ZOTC_REGAUTH_L7)]
    end
    subgraph Model["CDS analytical model"]
        D1[ZI_CustomerDim_L7]
        D2[ZI_ProductDim_L7]
        D3[ZI_OrderStatusDim_L7]
        CUBE["ZI_SalesOrderItemCube_L7<br/>#CUBE"]
        Q["ZC_SalesRevenueQuery_L7<br/>analytical query"]
    end
    subgraph AMDP["SQLScript"]
        TF["ZI_CustomerRanking_L7<br/>table function"]
        CL[ZCL_OTC_CUSTOMER_RANKING_L7]
        RK["ZC_CustomerRanking_L7<br/>Fiori list"]
    end
    DCL{{"DCL roles<br/>user → sales region"}}

    I & O & C & P --> CUBE
    D1 & D2 & D3 -.texts.-> CUBE
    CUBE --> Q
    O & C --> CL --> TF --> RK
    A --> DCL
    DCL -.filters.-> CUBE
    DCL -.filters.-> RK
```

| Object | What it shows |
|--------|---------------|
| `ZI_SalesOrderItemCube_L7` | **Cube** on item level with measures *net value* (SUM), *quantity* (SUM), *number of items* (SUM) and *number of orders* (COUNT DISTINCT), plus dimensions for customer, country, sales region, product, product category, status, and year / quarter / month derived from the order date |
| `ZI_CustomerDim_L7`, `ZI_ProductDim_L7`, `ZI_OrderStatusDim_L7` | **Dimensions** with text elements, so the query shows names instead of keys. Status texts come from the domain fixed values. |
| `ZC_SalesRevenueQuery_L7` | **Analytical query** (`define transient view entity … provider contract analytical_query`): regions and customers in the rows, years in the columns, every other characteristic free to drag in |
| `ZI_CustomerRanking_L7` + `ZCL_OTC_CUSTOMER_RANKING_L7` | **CDS table function implemented by AMDP**. SQLScript with window functions (`RANK() OVER`, running `SUM() OVER`) classifies customers into **A / B / C**: A for the top 80 % of released revenue, B for the next 15 %, C for the rest. |
| `ZC_CustomerRanking_L7` + `ZUI_SALESANALYTICS_L7` | The ranking as a Fiori Elements list, with the ABC class colour-coded |
| `ZI_SalesOrderItemCube_L7.dcls`, `ZC_CustomerRanking_L7.dcls` | **Access control**: a user only sees customers in the sales regions assigned to them in `ZOTC_REGAUTH_L7` (`where _RegionAuth.UserName = aspect user`) |

**Why a mapping table instead of an authorization object?** A PFCG-based role (`aspect pfcg_auth`) needs an
authorization object, an IAM app, a business catalog and a business role assigned by an administrator. That is the right
choice in a customer system, but on the shared trial you can't assign roles to yourself. The mapping table shows the same
row-level security, and `ZCL_OTC_ANALYTICS_SETUP_L7` maintains it for you.

**Why no Analytical List Page?** An ALP needs a Fiori app generated in SAP Business Application Studio, which is not part
of the trial. The analytical query's **Data Preview** in ADT gives you the same pivoting and drill-down in the browser,
and the optional InA service (`ZUI_SALESREVENUE_INA_L7`) lets SAP Analytics Cloud consume the query.

## Repository layout

```
order-to-cash-hub/
├── .abapgit.xml                 abapGit settings (folder logic PREFIX, starting folder /src/)
├── README.md
├── docs/architecture.md
└── src/
    ├── package.devc.xml         root package
    ├── core/                    sub-package <root>_CORE: Phase 1
        ├── zotc_*_l7.tabl.xml               tables (order, item, customer, product)
        ├── zotc_status_l7.doma/.dtel.xml    status domain with fixed values
        ├── ezotc_order_l7.enqu.xml          lock object
        ├── zotc_l7.msag.xml                 message class
        ├── zr_/zc_/zi_*.ddls.*              CDS view entities
        ├── zc_*.ddlx.*                      metadata extensions (UI)
        ├── zr_/zc_salesorder_l7.bdef.*      behavior definitions
        ├── zui_salesorder_l7.srvd.*         service definition
        ├── zbp_r_salesorder_l7.clas.*       behavior pool (handlers, saver, EML tests)
        ├── zcl_otc_order_api_l7.clas.*      legacy-style order API (+ tests)
        ├── zcl_otc_credit_check_l7.clas.*   credit check (+ tests)
        ├── zcl_otc_demo_data_l7.clas.*      demo data generator
        ├── zcx_otc_message_l7.clas.*        RAP message class
        └── zif_otc_constants_l7.intf.*      constants
    └── analytics/               sub-package <root>_ANALYTICS: Phase 2
        ├── zotc_regauth_l7.tabl.xml               user → sales region assignments
        ├── zi_*dim_l7.ddls.*                      dimensions (customer, product, status)
        ├── zi_salesorderitemcube_l7.ddls/.dcls.*  cube + access control
        ├── zc_salesrevenuequery_l7.ddls.*         analytical query
        ├── zi_customerranking_l7.ddls.*           table function
        ├── zcl_otc_customer_ranking_l7.clas.*     AMDP implementation (+ ranking and cube tests)
        ├── zc_customerranking_l7.*                ranking view, access control, UI annotations
        ├── zui_salesanalytics_l7.srvd.*           OData V4 service (ranking app)
        ├── zui_salesrevenue_ina_l7.srvd.*         InA service (optional, for SAP Analytics Cloud)
        └── zcl_otc_analytics_setup_l7.clas.*      assigns sales regions to you (F9)
```

Phase 3 will be added as the sub-package `src/integration/`.

## Installation on the BTP trial

The BTP ABAP trial is **one shared system** for all trial users. Every object name therefore carries the
suffix `_L7`. If you fork this repository, choose your own two-character suffix and replace `_L7` / `_l7`
everywhere, file names included, so your objects don't collide with someone else's.

**Prerequisites:** an SAP BTP trial account with the ABAP environment, Eclipse with ADT, and the
**abapGit Repositories** view in ADT (the BTP abapGit plugin works with Git URLs only, not ZIP files).

1. **Put the project on GitHub.** The ABAP system pulls straight from the repository, so push this folder
   to its own (public) GitHub repository.
2. **Create the root package** in ADT: *New → ABAP Package*
   - Name: `ZOTC_L7`, description "Order-to-Cash Hub"
   - Software component: `ZLOCAL`, no transport request needed for ZLOCAL
3. **Link and pull**: *Window → Show View → abapGit Repositories* → `+` → paste the GitHub URL →
   package `ZOTC_L7` → *Pull*. abapGit creates the sub-packages `ZOTC_L7_CORE` and `ZOTC_L7_ANALYTICS`
   from the `src/core/` and `src/analytics/` folders.
4. **Activate** all inactive objects: *Ctrl+Shift+F3*, select all. If an object fails on the first run because of
   dependency order, activate again.
5. **Create the service binding**, which is not part of the repository because it is system-specific:
   right-click `ZUI_SALESORDER_L7` → *New Service Binding*
   - Name: `ZUI_SALESORDER_O4_L7`, binding type **OData V4 – UI**
   - Activate it, then click **Publish**.
6. **Load demo data**: open `ZCL_OTC_DEMO_DATA_L7` and press **F9**. The console shows how many orders were
   released, put on credit hold or cancelled.
7. **Open the app**: in the service binding select `SalesOrder` → **Preview**.

8. **Analytics setup**: run `ZCL_OTC_ANALYTICS_SETUP_L7` with **F9**. It assigns the sales regions to your user,
   except `OST`, which is left out on purpose so you can see the access control working.
9. **Revenue query**: right-click `ZC_SalesRevenueQuery_L7` → *Open With → Data Preview*. A browser tab opens with
   the query. Drag *Product Category* or *Year/Month* into the rows, filter on *Status = Released*. The customer in
   region `OST` is missing, because the access control filters it out.
10. **Customer ranking app**: right-click `ZUI_SALESANALYTICS_L7` → *New Service Binding*
    `ZUI_SALESANALYTICS_O4_L7` (OData V4 – UI), activate, publish, and preview `CustomerRanking`.
11. *Optional:* bind `ZUI_SALESREVENUE_INA_L7` as **InA – UI** to consume the query from SAP Analytics Cloud.

> Try this: open an order of *Kleiner Laden KG* (credit limit 8,000 EUR) and press **Release**. The order goes to
> *Credit Block* with a warning that says by how much the limit was exceeded.

## Running the tests

Right-click the package `ZOTC_L7` → *Run As → ABAP Unit Test* (or *Ctrl+Shift+F10*).

| Test class | Kind | What it covers |
|------------|------|----------------|
| `ZCL_OTC_ORDER_API_L7` → `ltc_order_api` | SQL test doubles | Numbering, currency, pricing, totals, change flags, status rules, buffer save/discard (16 tests) |
| `ZCL_OTC_CREDIT_CHECK_L7` → `ltc_evaluate` | Pure unit | Credit rule: within, at and above the limit, open exposure, blocked customer (5 tests) |
| `ZCL_OTC_CREDIT_CHECK_L7` → `ltc_check_order` | SQL test doubles | Only released orders count towards exposure; unknown customers are held (2 tests) |
| `ZBP_R_SALESORDER_L7` → `ltc_sales_order` | EML integration | Deep create, field-bound messages, release / credit block, feature control, cancel, read by association (9 tests) |
| `ZCL_OTC_CUSTOMER_RANKING_L7` → `ltc_ranking` | CDS test doubles, real SQLScript | Only released revenue counts, ranks, shares, ABC classes, customers without revenue (4 tests) |
| `ZCL_OTC_CUSTOMER_RANKING_L7` → `ltc_cube` | CDS test doubles | Cube joins and aggregation by region, derived year / month / quarter (2 tests) |

No test writes to the real tables. The SQL and CDS test environments replace them with doubles, and the EML tests
end with `ROLLBACK ENTITIES`. The cube tests read `WITH PRIVILEGED ACCESS`, so they don't depend on your region assignments.

## Design decisions

**Why unmanaged?** Most customer systems already have order logic in function modules or classes. Rewriting it as
a managed BO duplicates rules and risks regressions. An unmanaged BO keeps one source of truth: the handlers only
translate between RAP and the API. The companion project *Travel Expense Management* shows the managed + draft
alternative.

**Why no draft?** The legacy API has its own buffer and no draft concept. Adding draft would mean a second,
RAP-managed persistence next to the API's. A side effect is that *"at least one item"* cannot be checked at save
time, because a non-draft UI creates the header before the items exist. The rule is enforced on **release**
instead, which is also where the business needs it.

**Why does `read` go through the API?** EML reads in the same transaction (feature control, action results) must
see changes that are still in the API buffer. List reports still read through CDS, straight from the tables.

**Why is the credit check a separate class with a pure `evaluate` method?** The rule is the part that changes
most often. Keeping it free of database access makes it trivial to unit-test and to swap out, for example for an
external credit service in Phase 3.

**Why `MAX + 1` numbering?** It is what many older custom APIs do, and it keeps the trial setup free of extra
objects. A production version would use a number range object (`cl_numberrange_runtime`).

## Limitations and roadmap

- Not activated on SAP BTP yet, because the trial system wasn't available. The 23 tests for the order API and the
  credit check run on my PC through the abaplint transpiler. The other 15 (RAP behavior pool and analytics) need BTP
  and haven't been run.
- No real authorization object yet. The global authorization handler shows where it would be checked.
- `MAX + 1` numbering is not safe under heavy parallel load (see above).
- The ranking is calculated over **all** customers; the access control only hides rows, so ranks can have gaps for a
  restricted user. This is deliberate: an A customer stays an A customer, whoever looks at it.
- Single currency per customer and no currency conversion (the expense project covers conversion). The ranking ranks
  per currency, and the query shows one column per currency.
- **Phase 3 – Integration**: an external credit-rating call over outbound HTTP, an application job that
  re-checks credit-blocked orders, a RAP business event on release, a custom entity, and an OData V4 Web API.

## License

[MIT](LICENSE)
