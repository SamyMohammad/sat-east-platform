-- PAY-02: a student can cancel an order that is still awaiting payment.
-- Its own file: a new enum value cannot be used in the transaction that adds it, so
-- 20261207100400_pay02_cancel_order.sql (which uses it) runs as a separate migration.
alter type public.order_status add value if not exists 'cancelled';
