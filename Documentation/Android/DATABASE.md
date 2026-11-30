# Database

Room schema 1 holds a validated workspace snapshot. A Room transaction reads, applies and validates each mutation before replacing the prior value. The checked-in schema records version 1. A future schema change requires an explicit migration and upgrade verification. This phase does not use destructive migration fallback.
