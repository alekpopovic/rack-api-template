# Optional diagnostic assistant

Use an approved OpenAI-compatible base URL ending in /v1/ or a local Ollama endpoint. Use a dedicated key for hosted inference. Install ai and integrations. From the operator console in Ruby call RackApi::Assistant.new(tenant).explain(503) { |chunk| print chunk }. Only a numeric HTTP status is accepted. Never execute model output.

For retrieval, apply documents.sql on a separate pgvector database. Call index(db, excerpt) only for reviewed, public documentation chunks, then pass db: db to explain. All excerpts and queries are sent to the configured model. Keep one embedding dimension per tenant. Reserve daily units in Redis using input bytes plus the completion limit, including failed attempts. This conservative estimate is independent of provider billing.

Pipe a documentation question to `bundle exec bin/assist demo docs`. The CLI sends up to four matching paragraphs from the public guides with the question and prints the source paths. Review custom guide contents before using a hosted provider.

Pipe `bundle exec bin/benchmark` into `bundle exec bin/assist demo performance` for optimization suggestions based on allowlisted numeric measurements. Identifiers, raw request logs and free-form fields are omitted.

After `make coverage`, run `bundle exec bin/assist demo tests records/create_contract >tmp/draft.txt`. Only the contract name, field declarations and uncovered line numbers are used. Review and adapt generated suggestions before adding any tests.
