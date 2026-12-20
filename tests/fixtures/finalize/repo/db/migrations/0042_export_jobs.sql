-- One row per requested invoice export.
CREATE TABLE export_jobs (
  id BIGSERIAL PRIMARY KEY,
  org_id BIGINT NOT NULL REFERENCES orgs(id),
  requested_by BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  row_count INTEGER
);

CREATE INDEX export_jobs_org_id_idx ON export_jobs (org_id);
