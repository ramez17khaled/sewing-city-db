# User guide

This guide explains how to use Sewing City day to day, screen by screen. It
assumes the software is already installed (see
[INSTALLATION.md](INSTALLATION.md)).

**Contents**

1. [Sign in](#1-sign-in)
2. [Who sees what: the roles](#2-who-sees-what-the-roles)
3. [First steps for the administrator](#3-first-steps-for-the-administrator)
4. [The catalogue](#4-the-catalogue)
5. [Customers](#5-customers)
6. [Orders](#6-orders)
7. [Invoicing](#7-invoicing)
8. [Collecting payments](#8-collecting-payments)
9. [Following the activity](#9-following-the-activity)
10. [Managing accounts over time](#10-managing-accounts-over-time)
11. [My space (every employee)](#11-my-space-every-employee)
12. [Employees (HR records)](#12-employees-hr-records)
13. [Purchasing: suppliers, materials, deliveries](#13-purchasing-suppliers-materials-deliveries)
14. [Production](#14-production)
15. [Bank: deposits, salaries, suppliers](#15-bank-deposits-salaries-suppliers)
16. [Reference lists](#16-reference-lists)
17. [SQL console (optional)](#17-sql-console-optional)
18. [Frequently asked questions](#18-frequently-asked-questions)

---

## 1. Sign in

1. Open the address given by your administrator in a browser (for example
   `http://192.168.1.20:8080` or `https://erp.your-company.com`).
2. Enter your **login** and **password**.
3. **First sign-in**: the password you received is temporary, the *New
   password* screen appears. Choose a personal one: at least 10 characters,
   at least one letter and one digit, not containing your login.

At the top right: your name, your role, the software version, the
**Password** button (to change it at any time) and **Log out**.

Good to know:

- The session closes by itself after 8 hours (adjustable by the administrator).
- **Log out** closes all your open sessions (on this computer and the others).
- After **5 wrong passwords**, the account is locked for 15 minutes.
- Forgot your password? Ask the administrator to reset it.
- Never share your account: every payment recorded carries the name of the
  person who entered it.

## 2. Who sees what: the roles

The tabs shown depend on your role.

| Tab | Admin | Management | Sales | Accounting | Purchasing | Production |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Dashboard | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ (no amounts) |
| My space | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ |
| Invoices | ✔ | read | ✔ | ✔ | | |
| Orders | ✔ | read | ✔ | read + invoice | read + supplier | read + progress |
| Catalogue | ✔ | read | ✔ | read | read | read |
| Customers & suppliers | ✔ | read | ✔ | read | read | |
| Purchasing | ✔ | read | | read | ✔ | |
| Stock & production | ✔ | read | | | ✔ (materials) | ✔ (production) |
| Employees | ✔ | read | | ✔ | | |
| Bank & payroll | ✔ | read | | ✔ | | |
| Audit | ✔ | ✔ | | ✔ | | |
| DB explorer | ✔ | ✔ | | | | |
| Administration | ✔ | | | | | |

Reserved actions:

- **Create or edit** customers, products, orders: Sales, Admin.
- **Invoice** an order, **print** an invoice: Sales, Accounting, Admin.
- **Record a customer payment**: Sales, Accounting, Admin.
- **Start production / mark as ready**: Sales, Production, Admin.
- **Cancel** an order: Sales, Admin.
- **Suppliers, raw materials, deliveries**, supplier of an order: Purchasing, Admin.
- **Record a production**: Production, Admin.
- **Employee records** (position, salary, bank account): Accounting, Admin.
- **Bank deposits, salaries, supplier payments**: Accounting, Admin.
- **Reference lists**, user accounts: Admin.

## 3. First steps for the administrator

To do once, right after the installation.

### 3.1 Company details

*Administration → Company*: name, year founded, phone numbers, email. The name
replaces "Sewing City" at the top of the screen; the name, address and phone
numbers are printed on the invoices. Click **Save**.

### 3.2 Employee accounts

First create the employees' records in the **Employees** tab (see
[12](#12-employees-hr-records)), then *Administration → + New user*:

| Field | Example | Note |
|---|---|---|
| Login | `r.khoury` | lowercase letters, digits, `.` `_` `-`; 3 to 50 characters |
| Display name | Rania Khoury | shown at the top of the screen and in the logs |
| Role | Sales | see the table above; choose the smallest role that is enough |
| Email | optional | |
| Linked employee | Rania Khoury (Sales) | optional, see below |
| Temporary password | empty | left empty, it is generated automatically |

Click **Create the account**: the temporary password is displayed **only
once**. Write it down and give it to the employee in person; they will change
it at their first sign-in.

**Linked employee**: link the account to the person's employee record. A
salesperson linked to her record automatically appears as the *seller* on the
invoices she creates, is preselected as *received by* on payments, and sees
her salary and work in *My space*.

The **Roles and access** table on the same page reminds the rights of each role.

## 4. The catalogue

**Catalogue** tab: every product the company makes and sells.

- **Search** by name, model, colour; filter by **category**; tick
  **Inactive** to also see withdrawn products.
- **+ New product** (Sales, Admin):
  - **Name** (e.g. *Satin evening dress*), **Model** (e.g. *Evening dress*),
    **Category** (Clothing, Curtains...), **Age group**, **Colour**, **Price**
    in dollars.
  - The model does not exist? **+ New model**, give a name and a remark (e.g.
    "Satin with bead embroidery"), then **Create**.
- **Edit**: click the product's row. Changing the price **never** changes
  invoices already issued.
- **Withdraw a product**: untick **Active product**. It can no longer be
  ordered but stays in the history (a product already ordered cannot be
  deleted).

Catalogue prices are in dollars; an invoice in Lebanese pounds converts them
with the day's rate (see [7](#7-invoicing)).

## 5. Customers

**Customers & suppliers** tab, **Customers** card.

- **Search** by name, phone, email or city.
- **+ New customer** (Sales, Admin): first name, last name, phone, email,
  **city** then **street**. If the street is not in the list, choose
  **+ New street…** and type its name: it is added for the next customers.
- **Edit**: click the customer's row.
- Business customers (hotel, school...) are entered the same way, for example
  first name *Al Shams*, last name *Hotel*.

Further down, **Customer balances** shows what each customer still owes (per
currency) and **Supplier balances** what the company owes each supplier.

## 6. Orders

**Orders** tab. At the top, the number of orders at each step: *Pending*,
*In production*, *Ready*, *Delivered*, *Cancelled*.

### 6.1 Taking an order

**+ New order** (Sales, Admin):

1. **Customer**: type a few letters in *Filter customers* then click the right
   customer. New customer? **+ New customer**: after creating it, you come
   back to the order with the customer selected.
2. **Date** (today by default) and **Remark** (e.g. "fitting on 10/05").
3. **Products**: for each line, the product, the **quantity** and the
   **characteristics** chosen by the customer (size, embroidery colour,
   dimensions...). **+ Add a product** for another line, **×** to remove one.
   The catalogue total updates as you type.
4. **Create the order**: it opens with its number (e.g. *C-37*).

### 6.2 Following an order

Click an order to open it. Depending on your role:

- **Start production**, **Mark as ready**, **Back to pending**: follow the
  workshop's progress.
- **Record a production for this order** (Production): see [14](#14-production).
- **Add / remove a product** (Sales): possible until the order is invoiced.
- **Raw material supplier** (Purchasing): choose the supplier delivering the
  fabric and supplies for this order.
- **Cancel the order** (Sales): impossible once invoiced.
- **Production**: list of the productions recorded for the order.

## 7. Invoicing

When the order is ready and handed to the customer, open it (Sales,
Accounting, Admin), **Invoice the order** section:

1. **Currency**: `USD`, `LBP` or `EUR`.
2. If the currency is not the dollar: **Rate**, i.e. how many pounds (or
   euros) for 1 dollar, e.g. `89500`. Catalogue prices are multiplied by this
   rate.
3. **Date** of the invoice.
4. **Create the invoice**.

The invoice (e.g. *F-17*) opens immediately and the order becomes
**Delivered**. An order can be invoiced only once, and can no longer be
changed afterwards.

**Print or get a PDF**: in the invoice, click **Print / PDF (2 copies)**. A
page opens with the customer copy and the company copy (company header,
customer, products, total, payments received, signature boxes). Click
**Print / Save as PDF**, then choose your printer or "Save as PDF".

## 8. Collecting payments

**Invoices** tab: filter by *Unpaid*, *Partly paid* or *Paid* and click an
invoice to open it (products, payments already received,
**Total / Paid / Balance**).

**Record a payment** (Sales, Accounting, Admin):

| Field | Explanation |
|---|---|
| Amount | suggested = the balance due; type the amount actually received |
| Currency | the currency the customer pays in |
| Rate | only if the payment's currency differs from the invoice's (see below) |
| Method | cash, cheque, transfer or card |
| Date | payment date |
| Received by | the employee collecting the money (you, if your account is linked to your record) |
| Description | optional, e.g. "2nd instalment" |

**Paying in instalments**: record each instalment when it is received. The
invoice goes from *Unpaid* to *Partly paid* then *Paid*.

**Paying in another currency**: the rate says how much **1 unit paid** is
worth in the invoice's currency.

- Dollar invoice paid in pounds: 1 LBP = 1/89,500 $, type `0.0000111732`.
  Example: 8,950,000 LBP count as 100 $.
- Pound invoice paid in dollars: 1 $ = 89,500 LBP, type `89500`.

**The database protects your accounts**: a payment is refused (red message)
if it exceeds the balance due, if it is dated before the invoice, or if a
rate other than 1 is given in the invoice's currency. A payment already
deposited at the bank can no longer be changed or deleted.

## 9. Following the activity

- **Dashboard**: number of customers, orders in progress, open invoices and
  balance to collect, cash not yet deposited at the bank, stock alerts; charts
  of the monthly revenue (per currency: dollars and pounds are never added
  together), invoice status, orders by status, best-selling products. Click a
  card to open the matching tab.
- **Stock & production**: stock of each raw material compared with its
  re-order level (in red: re-order), pieces produced per employee, production
  history.
- **Bank & payroll**: money in and out per bank and currency, salaries paid
  each month, all transactions.
- **Audit**: every payment and bank transaction, with the date, the author
  and the values before / after.
- **DB explorer** (Admin, Management): every table and view of the database,
  their structure, their links (with a diagram) and their data (search, sort,
  paging; click an underlined value to open the linked row). Table and column
  names follow the original analysis (MCD / MLD) of the project, in French.

## 10. Managing accounts over time

**Administration** tab, click a user:

| Situation | Action |
|---|---|
| An employee changes position | change their **Role**; they are logged out and get their new access at the next sign-in |
| An employee leaves the company | untick **Active account**: they are logged out immediately, their history is kept |
| Forgotten password | **Reset the password**: a new temporary password is displayed |
| Account locked after failed attempts | **Unlock** |

You cannot deactivate your own account or remove your own administrator role,
and at least one active administrator always remains.

**Sign-in log** (same tab): successful sign-ins, failures, locks and account
changes, with the IP address. Check it whenever in doubt.

## 11. My space (every employee)

**My space** tab, visible to everyone once the administrator has linked your
account to your employee record:

- your **base salary**, your **latest transfer** and your **seniority**;
- **My record**: department, specialty, contact details, bank and account
  (only the last 4 digits are shown);
- **My salaries**: each month paid, the amount, the transfer date;
- **My production**: pieces made per month and latest pieces;
- **Payments I collected** (salespeople, accountants);
- **My account**: login, role, last sign-in, password change.

You only see **your** information. Something wrong in your record? Ask
Accounting to correct it.

## 12. Employees (HR records)

**Employees** tab (Accounting, Admin; Management read-only). Search by name,
department or specialty; tick **Former** to see employees who left.

**+ New employee**: first name, last name, father's first name, date of birth,
phone, email, address (city then street), **department**, **specialty**,
hiring date, **monthly salary** and its currency, **payment** (a bank branch
and the account number, or "Cash"). The employee must be at least 16 at
hiring.

**Edit**: click the employee. When someone leaves, untick **Active employee**:
they will no longer receive a salary and their history is kept. Also
deactivate their account in *Administration*.

To let an employee sign in: *Administration → New user*, then link the account
to their record (**Linked employee**).

## 13. Purchasing: suppliers, materials, deliveries

**Purchasing** tab (Purchasing, Admin; Management and Accounting read-only).

- **Suppliers**: **+ New supplier** (company name, contact, phone, address).
  The *Amount owed* column shows what the company still owes each one. Click
  a supplier to edit it.
- **Delivery notes**: when a supplier delivers, click **+ Receive a
  delivery**: supplier, date, currency, related order (optional), then one
  line per material (quantity, unit price). The stock goes up immediately.
  Click a delivery note to see its details.
- **Raw materials** (*Stock & production* tab): **+ New material** (name,
  description, brand, unit, re-order level). A brand or unit is missing?
  **+ New brand** / **+ New unit** in the same form. Click a material to
  change its re-order level: below it, the material shows in red "Re-order".

## 14. Production

**Stock & production** tab → **+ Record a production** (Production, Admin),
or directly from an order: **Record a production for this order**.

1. **Order** (or "No order" to make items for stock): the product list is then
   limited to the order's products, with the customer's choices.
2. **Product**, **quantity produced**, **date**.
3. **Materials used**: one line per material with the quantity; the available
   stock is shown and the database refuses a quantity above the stock.
4. **Employees**: who made how many pieces (at most the quantity produced).

The order automatically becomes *In production*; the pieces appear in each
employee's *My space*.

## 15. Bank: deposits, salaries, suppliers

**Bank & payroll** tab, **Operations** card (Accounting, Admin). At the top,
the amount collected and not yet deposited.

- **Deposit the cash**: choose the branch and the date. All customer payments
  not yet deposited are grouped into one transaction per currency; they can
  no longer be modified.
- **Pay salaries**: choose the month. The preview shows for each employee
  *To pay*, *Already paid*, *Cash* (no bank account) or *Not hired yet*. The
  **Pay N salaries** button creates one transfer per employee. An employee is
  **never paid twice** for the same month, even if you click twice.
- **Pay a supplier**: supplier (with the amount owed), amount, currency,
  method (transfer, cheque, cash), branch, employee paying, description (e.g.
  "DN-6").

Every operation is written to the **audit log** with its author.

## 16. Reference lists

*Administration → Reference lists* (Admin): categories, colours, age groups,
brands, units, departments, specialties, banks, bank branches, countries,
provinces, cities, currencies.

- **Add**: at the bottom of the list (for a branch: its phone and bank; for a
  city: its province; for a currency: its ISO code).
- **Rename**: edit the text then click **✓**.
- **Delete**: **×**. A value already in use (by a product, an employee...) is
  refused.
- The departments *Administration, Purchasing, Sales, Production, Accounting*
  are used by the business rules: they can be neither renamed nor deleted.
  Neither can the US dollar and the Lebanese pound.

> The banks delivered with the installation are **fictitious examples**:
> replace them with yours from the start.

## 17. SQL console (optional)

All the daily work is done in the interface. The SQL console remains
available for an IT person (custom queries, statistics):

```bash
sudo docker compose exec db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" sewing_city'
```

Example queries (best customers, material cost per product...) are in
[`sql/09_example_queries.sql`](../sql/09_example_queries.sql). The business
rules apply in the console too.

## 18. Frequently asked questions

**Is the software really free?**
Yes, under the MIT license: no license, no subscription, no user limit, and
you can adapt it to your company. It comes without warranty: back up your
data.

**Is Internet needed?**
No. It works on the company's local network. Internet is only needed to
download the installation and the updates.

**Where is my data?**
On your server only, in the MySQL database. Nobody else has access to it.

**Can I use it from a phone?**
Yes, the interface adapts to small screens; you just need to be on the
company network (or the interface must be published over HTTPS).

**How many users?**
As many as needed; a small server is enough for about twenty workstations.

**My business is not sewing: can I use it?**
Yes if you make and sell products to order: models, categories and colours
are free to fill. The interface's wording stays that of a workshop.

**I made a mistake on a paid invoice.**
Payments deposited at the bank and bank transactions cannot be deleted
(accounting protection). Correct it with a reverse entry, with your
accountant.
