-- Чайові від клієнта в завершеному записі (← Appointment.tipAmount).
-- Окремо від оплати послуг (final_price) і повернення коштів.
-- Запускати в SQL Editor після попередніх міграцій. Потрібно для синхронізації (S5), до того — не обов'язково.

alter table public.appointments
    add column if not exists tip_amount numeric(12, 2) check (tip_amount is null or tip_amount > 0);
