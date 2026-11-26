# Fam-Fin: Supabase staging integration

Status: **SCHEMA PREPARED / NOT DEPLOYED**. The GitHub Pages production page MUST remain a placeholder until authentication, data protection and backups are verified.

## Setup checklist

1. Connect Supabase in ChatGPT, then create/identify a **staging** Supabase project (not production).
2. Review `supabase/migrations/20261126_001_starter.sql` and apply it only to staging.
3. Configure Supabase Auth for two separately authenticated adults. Never expose `service_role` or DB passwords in browser source or GitHub.
4. Create a household while authenticated; an empty snapshot and owner membership will be created by trigger.
5. Implement and test an **audited invitation** mechanism for the second account. Do not grant access merely by choosing an email in the browser.
6. Implement a frontend adapter using project URL and **publishable/anon key only**, Supabase Auth session, RLS-protected reads and `fam_fin_save_snapshot` with revision checks. Never put financial JSON in public GitHub commits.
7. Test isolation between family A/B, signed-out access rejection, conflict between two devices, malicious input, backup/export/restore and network loss. Verify JSON import does not overwrite another device's newer records.
8. Remove demo initialization and data-reset buttons from production. Preview and production must use separate Supabase projects and credentials.
9. Promote approved version to `main` only after user approval; keep `production/index.html` placeholder until then.

## Important limitations

- The starter stores the *whole household* record as one JSON snapshot. This is convenient for the existing HTML app but is not yet suitable for fine-grained simultaneous edits by two people. Revision conflicts are rejected, not silently merged. A production-grade per-transaction schema may be needed.
- Supabase is **not connected** merely by committing this SQL to GitHub.
- No claim of full security or successful SQL execution is made. RLS and RPC behavior must be tested in an actual staging database.
- JSON file backup is still required; CSV/XLSX export is **not** a recoverable app backup.
