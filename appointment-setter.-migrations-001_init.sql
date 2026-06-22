-- v1 schema: single-tenant (your business), but tenant_id is included
-- on every table so multi-tenancy later is an ALTER, not a rewrite.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS leads (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_name TEXT NOT NULL,
  trade_category TEXT,
  source TEXT NOT NULL,                 -- e.g. 'google_maps'
  source_place_id TEXT,                  -- Google Places place_id, for dedup
  contact_email TEXT,
  contact_phone TEXT,
  address TEXT,
  website TEXT,
  google_rating NUMERIC,
  status TEXT NOT NULL DEFAULT 'new',
  -- new -> emailed -> replied -> sms_followup -> booked -> paid -> won -> lost
  consent_sms BOOLEAN NOT NULL DEFAULT false, -- set true only after reply/opt-in
  ai_score INT,                           -- 0-100 lead quality score
  last_contacted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (source, source_place_id)
);

CREATE INDEX IF NOT EXISTS idx_leads_status ON leads(status);
CREATE INDEX IF NOT EXISTS idx_leads_email ON leads(contact_email) WHERE contact_email IS NOT NULL;

CREATE TABLE IF NOT EXISTS messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  lead_id UUID NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
  channel TEXT NOT NULL,                 -- 'email' | 'sms'
  direction TEXT NOT NULL,                -- 'outbound' | 'inbound'
  subject TEXT,
  body TEXT NOT NULL,
  ai_generated BOOLEAN NOT NULL DEFAULT false,
  provider_message_id TEXT,
  status TEXT NOT NULL DEFAULT 'queued',  -- queued | sent | failed | delivered
  error TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_messages_lead ON messages(lead_id);

CREATE TABLE IF NOT EXISTS payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  lead_id UUID REFERENCES leads(id) ON DELETE SET NULL,
  stripe_session_id TEXT UNIQUE,
  stripe_payment_intent TEXT,
  amount_cents INT,
  currency TEXT DEFAULT 'gbp',
  status TEXT NOT NULL DEFAULT 'pending', -- pending | paid | failed | refunded
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Idempotency log for webhook/event processing — prevents double-handling
-- the same Stripe event or double-sending the same outreach batch.
CREATE TABLE IF NOT EXISTS processed_events (
  id TEXT PRIMARY KEY,         -- e.g. stripe event id
  type TEXT NOT NULL,
  processed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS run_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  job_name TEXT NOT NULL,
  status TEXT NOT NULL,        -- 'success' | 'failed'
  details JSONB,
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  finished_at TIMESTAMPTZ
);
