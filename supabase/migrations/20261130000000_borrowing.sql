-- Borrowing: money YOU borrowed from someone else.
--
-- A row in `loans` now goes one of two ways (`direction`):
--   'lent'     : you lent it, so they owe you.
--   'borrowed' : you borrowed it, so you owe them.
-- Either way, `person` is the OTHER person, and `lent_on` is the day the money
-- changed hands.
--
-- A loan and its payments are still not spending or income, so none of them
-- are rows in `transactions`. Only account balances change, and only when an
-- account is named:
--
--                    lent          borrowed
--   the loan         money out     money in
--   a payment        money in      money out
--
-- There are no new tables, so Row Level Security from the loans migration
-- still covers everything. The "can't pay back more than the loan" trigger
-- works for both directions.

-- ---------------------------------------------------------------------------
-- Allow 'borrowed' too. The default stays 'lent', so old loans don't change.
-- ---------------------------------------------------------------------------
alter table public.loans
  drop constraint loans_direction_check,
  add constraint loans_direction_check
    check (direction in ('lent', 'borrowed'));

-- ---------------------------------------------------------------------------
-- Balances:
--   opening + income - expenses - transfers out + transfers in
--   - money you lent        + money you borrowed
--   + repayments you got    - payments you made
-- security_invoker keeps Row Level Security working through the view.
-- ---------------------------------------------------------------------------
create or replace view public.account_balances
with (security_invoker = true)
as
select
  a.id as account_id,
  a.user_id,
  (
    a.opening_balance_cents
    + coalesce((
        select sum(case when t.kind = 'income' then t.amount_cents else -t.amount_cents end)
        from public.transactions t
        where t.account_id = a.id and t.user_id = a.user_id
      ), 0)
    + coalesce((
        select sum(t.amount_cents)
        from public.transactions t
        where t.to_account_id = a.id and t.user_id = a.user_id
      ), 0)
    -- The loans themselves: borrowing puts money in, lending takes it out.
    + coalesce((
        select sum(case when l.direction = 'borrowed' then l.amount_cents else -l.amount_cents end)
        from public.loans l
        where l.account_id = a.id and l.user_id = a.user_id
      ), 0)
    -- Payments go the opposite way. A payment doesn't know its direction, so
    -- it is looked up on its loan.
    + coalesce((
        select sum(case when l.direction = 'borrowed' then -p.amount_cents else p.amount_cents end)
        from public.loan_payments p
        join public.loans l on l.id = p.loan_id and l.user_id = p.user_id
        where p.account_id = a.id and p.user_id = a.user_id
      ), 0)
  )::bigint as balance_cents
from public.accounts a;
