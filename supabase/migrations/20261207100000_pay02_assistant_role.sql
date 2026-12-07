-- PAY-02 / ADM-08: the assistant role (docs: 2026-12-07 manual-transfer design, D10).
-- Alone in its file: a new enum value cannot be used in the transaction that adds it.
alter type public.user_role add value if not exists 'assistant';
