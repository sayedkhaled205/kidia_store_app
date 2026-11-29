# Home headings and category artwork

The shared Home renderer selects optional Arabic/English heading translations using the actual app locale. Existing scalar headings remain the compatibility fallback. The editor exposes two language fields for each supported direct title/subtitle, preserves saved values during hydration, and synchronizes the scalar only on deliberate user edits.

Horizontal Quick Links now honor the configured visible column count. Image size is a maximum bounded by the available slot; grid and service layouts retain their behavior. Installed applications need a new build for these renderer capabilities. Subsequent artwork, headings, links and column-setting changes use the existing remote publication flow.

`server.patch` records the corresponding Laravel-only changes against the inspected deployment baseline: authenticated category artwork resolution, editor metadata, public URL hydration during publication, and optional heading translation validation. It contains no store settings or credentials. Reconcile the actual server source before applying it; the runtime application is deployed separately from this Flutter repository.

Category image overrides retain precedence over store thumbnails. Resolved URLs are scoped per store, cached briefly, bounded by one request deadline, and publication fails instead of silently replacing unresolved overrides with old artwork. The editor retains unsaved image selections during hydration and clears the previous store's image state when switching identities.

Validation includes the Home PHP contracts, category designer tests, bilingual editor serializer/hydration/receipt tests, locale parser/hydration tests, preview-language reporting, and responsive Quick Links interaction tests in both text directions.
