# Architecture rules

- Keep lineup voice and style definitions in a shared pure module used by the announcer and speech function so selection and synthesis stay consistent.
- Calculate live and saved playing time through the shared participation timeline, not current field slots; use prior goals to detect provably reversed legacy changes.
- Keep Fantasy ballots inaccessible through direct API grants and policies; expose only token-scoped personal votes and post-close aggregates meeting the per-criterion minimum so private ratings cannot leak.
- Run Fantasy SQL security fixtures in a rolled-back subtransaction when applying the schema so rules are tested without retaining demo records.
- Serialize portal device claims on the active access row; resolve phone-bound tokens only through private helpers, and keep visit records owner-scoped.
