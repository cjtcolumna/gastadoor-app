-- DEV ONLY: checks that lending and borrowing move account balances the right
-- way. This is NOT a migration. Run it by hand in the Supabase SQL Editor,
-- AFTER 20261130000000_borrowing.sql.
--
-- 1. Replace you@example.com below with the email you sign in with.
-- 2. Click Run. The result should say "ok".
--
-- It makes its own temporary account and removes it again. If a balance is
-- wrong it stops with an error, and the database then undoes the whole block,
-- so no test rows are left behind either way.

do $$
declare
  me uuid := (select id from auth.users where email = 'you@example.com');
  acct uuid;
  borrowed uuid;
  lent uuid;
  got bigint;
begin
  if me is null then
    raise exception 'No user with that email. Check the email at the top of this script.';
  end if;

  insert into public.accounts (user_id, name, type, opening_balance_cents)
  values (me, 'ZZ borrowing check', 'cash', 0)
  returning id into acct;

  -- Borrow 100.00 into the account: money goes in.
  insert into public.loans (user_id, direction, person, amount_cents, account_id)
  values (me, 'borrowed', 'Test lender', 10000, acct)
  returning id into borrowed;
  select balance_cents into got from public.account_balances where account_id = acct;
  if got is distinct from 10000 then
    raise exception 'After borrowing: expected 10000 cents, got %', got;
  end if;

  -- Lend 30.00 from it: money goes out.
  insert into public.loans (user_id, direction, person, amount_cents, account_id)
  values (me, 'lent', 'Test borrower', 3000, acct)
  returning id into lent;
  select balance_cents into got from public.account_balances where account_id = acct;
  if got is distinct from 7000 then
    raise exception 'After lending: expected 7000 cents, got %', got;
  end if;

  -- Pay 40.00 of what you borrowed: money goes out.
  insert into public.loan_payments (user_id, loan_id, amount_cents, account_id)
  values (me, borrowed, 4000, acct);
  select balance_cents into got from public.account_balances where account_id = acct;
  if got is distinct from 3000 then
    raise exception 'After your payment: expected 3000 cents, got %', got;
  end if;

  -- Get 10.00 back from what you lent: money goes in.
  insert into public.loan_payments (user_id, loan_id, amount_cents, account_id)
  values (me, lent, 1000, acct);
  select balance_cents into got from public.account_balances where account_id = acct;
  if got is distinct from 4000 then
    raise exception 'After their repayment: expected 4000 cents, got %', got;
  end if;

  -- Clean up. Deleting a loan deletes its payments too.
  delete from public.loans where id in (borrowed, lent);
  delete from public.accounts where id = acct;
end;
$$;

select 'ok: lending and borrowing move balances the right way' as result;
