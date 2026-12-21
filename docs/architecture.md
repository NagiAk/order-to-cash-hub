# Order-to-Cash Hub: Architecture

This document explains how the unmanaged RAP business object and the legacy-style API work together.
For the feature list and the installation steps, see the [README](../README.md).

## 1. Responsibilities

| Component | Owns | Does not own |
|-----------|------|--------------|
| **Handlers** (`lhc_salesorder`, `lhc_salesorderitem`) | Translating EML ↔ API: `%control` → `_X` flags, API messages → `%msg` / `%element`, `mapped` / `failed` | Business rules |
| **Saver** (`lsc_zr_salesorder_l7`) | Mapping the RAP late phase onto the API (`check_before_save`, `save`, `cleanup`) | Data changes |
| **`ZCL_OTC_ORDER_API_L7`** | Buffer, numbering, pricing, totals, header checks, status transitions, database writes | RAP, UI |
| **`ZCL_OTC_CREDIT_CHECK_L7`** | The credit rule and reading the exposure | Status changes |
| **CDS views** | Read access for lists, search, value helps, UI annotations | Writes |

The API has **no dependency on RAP**: it could just as well be called from a report, a job or an RFC.
Only the behavior pool knows both worlds.

## 2. Transactional buffer

The API keeps two sorted internal tables, `orders` and `items`. Each row carries a change mode:

| Mode | Meaning | On `save` |
|------|---------|-----------|
| `' '` | Loaded from the database, unchanged | nothing |
| `C` | Created in this transaction | `INSERT` |
| `U` | Changed | `UPDATE` |
| `D` | Deleted | `DELETE` (order deletes its items too) |

- Rows are **loaded lazily**: `load_order` reads one order on first access, and `load_items` reads an order's items
  once and remembers that in `items_loaded_for`.
- Deleting a row that was created in the same transaction removes it from the buffer completely.
- Item numbers are calculated over all buffered items, **including deleted ones**, so a number is never reused
  within the transaction.
- `initialize` clears everything. RAP calls it in `cleanup` and `cleanup_finalize`, and `save` calls it after writing.

## 3. Request flows

### Create an order with items (one OData request, deep create)

```mermaid
sequenceDiagram
    participant UI as Fiori / EML
    participant H as lhc_salesorder
    participant API as ZCL_OTC_ORDER_API_L7
    participant S as lsc saver
    participant DB as Database

    UI->>H: CREATE SalesOrder (%cid ORDER)
    H->>API: create_order(order)
    API->>DB: SELECT customer (check + currency)
    API-->>H: order_id 4000000061, messages
    H-->>UI: mapped (%cid ORDER → 4000000061)
    UI->>H: CREATE BY \_Items (%cid_ref ORDER)
    Note over H: framework has already resolved %cid_ref to the new key
    H->>API: create_item(item)
    API->>DB: SELECT product (unit, price)
    API-->>H: item_no 000010 (total recalculated)
    H-->>UI: mapped item
    UI->>S: COMMIT
    S->>API: check_before_save()
    S->>API: save()
    API->>DB: INSERT order, INSERT items
    S->>API: cleanup → initialize()
```

### Release (action with credit check)

```mermaid
sequenceDiagram
    participant UI as Fiori
    participant H as lhc_salesorder
    participant API as ZCL_OTC_ORDER_API_L7
    participant CC as ZCL_OTC_CREDIT_CHECK_L7

    UI->>H: lock(order) → enqueue EZOTC_ORDER_L7
    UI->>H: get_instance_features → release enabled?
    UI->>H: EXECUTE release
    H->>API: read_items → at least one?
    H->>CC: check_order(order)
    CC-->>H: approved / blocked / excess
    H->>API: set_status(R or B)
    H-->>UI: result $self + success or warning message
```

## 4. Mapping RAP concepts to the legacy API

| RAP | API |
|-----|-----|
| `CREATE` + `mapped` | `create_order` / `create_item` return the new number |
| `UPDATE` with `%control` | `update_order( order, order_x )`: only flagged fields are copied |
| `failed` + `reported` | `messages` table with `msgty = 'E'`, see `has_errors` |
| `%element-Customer` etc. | Derived from the message number in `lcl_messages` |
| `READ` | `read_order` / `read_item` (buffer first, then database) |
| `lock` | Enqueue on `EZOTC_ORDER_L7`; items are locked through their order (`lock dependent`) |
| ETag | `LastChangedAt`, set by the API's `touch` on every change, including item changes |
| `check_before_save` | `check_before_save`: re-checks headers against current master data |
| `save` / `cleanup` | `save` / `initialize` |

## 5. Feature control

| Operation | Enabled when |
|-----------|--------------|
| Update order, create / update / delete items | `is_editable( status )`: Open or Credit Block |
| Delete order | status is not Released |
| `release` | `is_transition_allowed( status → Released )`: Open or Credit Block |
| `cancel` | `is_transition_allowed( status → Cancelled )`: anything except Cancelled |

The API checks the same rules again. Feature control is a UI convenience, not the only line of defence.

## 6. Testing strategy

```mermaid
flowchart LR
    A["ltc_evaluate<br/>pure rule, no DB"] --> B["ltc_check_order<br/>SQL doubles"]
    B --> C["ltc_order_api<br/>SQL doubles, API buffer"]
    C --> D["ltc_sales_order<br/>EML through handlers + API"]
```

- **Rule tests** pass all input as parameters and run in microseconds.
- **SQL test doubles** (`cl_osql_test_environment`) replace the four tables, so the API and the credit check run
  their real `SELECT`s against controlled data.
- **EML integration tests** go through the RAP runtime, the handlers, the API and the credit check together. They never
  commit: `ROLLBACK ENTITIES` resets the API buffer through the saver's `cleanup`.
- The API is a singleton, so every test class calls `initialize` (directly or via `ROLLBACK ENTITIES`) in `setup`.

## 7. Analytics (Phase 2)

### Cube grain and measures

The cube `ZI_SalesOrderItemCube_L7` has **one row per order item**. Header, customer and product attributes are joined
in (inner joins, so items of deleted master data drop out). Because the grain is the item, an order with three items
appears three times. That is why *number of orders* is a `COUNT_DISTINCT` on `SalesOrder`, while *number of items*
is a plain `SUM` of the constant 1.

Year, quarter and month are derived from the order date inside the cube (`substring` + `cast`, annotated with
`@Semantics.calendar.*`). This avoids a dependency on a calendar view and keeps the cube testable with doubles of
just four tables.

### Access control

```mermaid
flowchart LR
    U["logged-on user<br/>(aspect user)"] --> A[(ZOTC_REGAUTH_L7<br/>user · region)]
    A --> V[ZI_SalesRegionAuth_L7]
    V -- "_RegionAuth [0..*]" --> CUBE[ZI_SalesOrderItemCube_L7]
    V -- "_RegionAuth [0..*]" --> RK[ZC_CustomerRanking_L7]
```

Both roles use the same condition, `_RegionAuth.UserName = aspect user`. With a to-many association this means
"a row is visible if **some** assignment of its region belongs to the user". The query (`#NOT_ALLOWED`) has no role of its
own; the analytical engine applies the cube's role.

### AMDP table function

`ZCL_OTC_CUSTOMER_RANKING_L7=>get_ranking` runs entirely in HANA:

| Step | SQLScript |
|------|-----------|
| Released revenue per customer | `SUM … GROUP BY customer_id` with `status = 'R'` |
| Keep customers without revenue | `LEFT OUTER JOIN` from the customer table, `COALESCE( …, 0 )` |
| Rank | `RANK() OVER ( PARTITION BY currency ORDER BY revenue DESC )` |
| Running share | `SUM( revenue ) OVER ( … ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW )` divided by the currency total |
| ABC class | share accumulated **before** the customer: < 80 % → A, < 95 % → B, else C |

Client handling: the table function is `#CLIENT_DEPENDENT` with `#SESSION_VARIABLE`, and the SQLScript filters
both tables on `SESSION_CONTEXT( 'CDS_CLIENT' )`.

### Testing analytics

- `ltc_ranking` runs the **real SQLScript** against CDS test doubles of the order and customer tables.
- `ltc_cube` checks joins, aggregation and the derived time fields. It reads `WITH PRIVILEGED ACCESS`, so the result
  doesn't depend on the region assignments of whoever runs the tests.
