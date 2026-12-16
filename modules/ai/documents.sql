CREATE EXTENSION IF NOT EXISTS vector;
CREATE TABLE IF NOT EXISTS ai_documents (
  id bigserial PRIMARY KEY,
  tenant text NOT NULL,
  excerpt text NOT NULL,
  embedding vector NOT NULL
);
CREATE INDEX IF NOT EXISTS ai_tenant ON ai_documents(tenant);
