# Product requirements — v0.1 dogfood

## Experiment

For seven days, determine whether a short, repeatable financial-news scan followed by deliberate, AI-assisted critical reading improves the user's ability to explain and transfer financial concepts. Article consumption is not a success metric; useful signals, completed reasoning, reflection, and transfer are.

## Primary loop

1. Open Barron’s, Financial Times, Yahoo Finance, or The Wall Street Journal directly from the Radar grid, with the option to advance through them in grid order.
2. Stop on one story worth understanding and read it in the persistent in-app browser.
3. Move to Learn without discarding browser position.
4. Attempt the Reading Check or TRACE questions before seeing feedback.
5. Use manual, deterministic mock, or explicitly consented OpenAI mentoring.
6. Save and later edit a learning card.
7. Record a daily reflection and complete the day-seven transfer test.

## v0.1 success criteria

- Builds and launches for an iOS 17 simulator and an automatically signed physical iPhone.
- A learner can open any of the four Radar sources and complete a serial scan using the publishers’ own pages.
- WebKit loads external HTTPS pages and retains normal persistent website data.
- A mock TRACE session completes without network access and survives restart.
- Real OpenAI feedback works when a valid Keychain credential, supported model, network, and consent are present.
- Cards can be searched, edited, exported, and deleted.
- Dashboard reports learning activity across the experiment.

## Explicit exclusions

No recommendations, trading, live portfolio tracking, market-data integration, publisher-content scraping, paywall bypass, app accounts, backend, analytics, or multi-provider production matrix. A local thesis/watchlist feature can be evaluated separately once its learning purpose and data boundary are defined.
