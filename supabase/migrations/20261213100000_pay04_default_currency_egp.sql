-- PAY-04: prices are EGP only until an international payment option exists (ADR-003). The old default
-- ("USD") gave every visitor without a country (the client sends none) a null price, so checkout
-- answered "This course can't be bought right now". `create_order` already accepts EGP only.
update public.settings
set value = value || '{"default": "EGP"}'::jsonb, updated_at = now()
where key = 'currency_by_country';
