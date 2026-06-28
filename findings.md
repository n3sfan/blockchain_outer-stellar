remote: https://outer-stellar-a409823faf24.instancer.sekai.team

complete_from_sui pays out exactly amount per attestation (recipient_amount + fee, both from pool).
Relayer signs amount = coin.value() — can't inflate. Router events (BatchDepositEvent / "router" topic) are ignored by the relayer (bridge.py:647 only queries DepositEvent; stellar relay only acts on "deposit" topic). Router functions just destroy your tokens — traps.
Buffer/release_buffer is never paid out — it only raises the cap ceiling (received + amount > CAP + buffered). Useless alone.
processed gate kills all replay once a transfer succeeds. No double-spend.
Player principal ceiling = 200: claim 100 (Stellar) + claim 100 (Sui) → bridge to Stellar, front-run own settlement w/ fee_recipient=player → keep full 100. Round-trips LOSE 1/8 (no front-run window on Sui side).

The only extra value = skimming honest bot's fees. But honest only churns its initial 100 Stellar SEKAI, decaying. Only the Sui→Stellar direction leaks (15s pending-tx publish, bridge.py:823). Sui-side completions have no pre-publish leak (bridge.py:736 — recorded after completion).

My math: honest Sui→Stellar skim ≈ 45. So 200+45 ≈ 245 < 250.


The relayer records the full signed attestation EVEN WHEN it fails to submit (bridge.py:695-707, _record_attestation always runs after _call_complete_on_sui, regardless of error). And the Sui completion path (bridge.py:736-755) SKIPS submitting if the Sui RPC looks unavailable even once during its 20s window (1s timeout check) — but still records the attestation. A skipped completion = message_id NOT processed = anyone can replay that attestation on Sui with fee_recipient=player.

So the full picture:

Hard ceiling without the bug: 100 (Stellar claim) + 100 (Sui claim→bridge, front-run own fee) + ~45 (skim honest's Sui→Stellar fees via the 15s pending leak) = ~245 < 250. By design — CAP=100, claim=100, target=250 forces finding the extra primitive.

The extra ~48: honest's Stellar→Sui fees currently go to the relayer because Sui-side has no pre-publish leak. BUT failed/skipped Sui completions leak a valid unprocessed attestation to /sui/<uuid>/attestations. Replay each with fee_recipient=player → skim those fees too. The player can even induce failures by flooding the Sui RPC during honest's bridge windows (relayer's 1s health check trips → skips → leaks).

Total potential ~293. Clears 250.

The probe is measuring honest's real traffic + how many Sui attestations come back failed/unprocessed (= free replays). Waiting on it.

