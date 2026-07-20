# Test data conventions

Data entered during exploration should be **realistic enough to exercise real
validation** and **identifiable enough to find and delete afterward**. Those two
goals pull against each other; the conventions below resolve them.

## The prefix rule

Every free-text identifier you create gets a recognizable marker:

```
e2e-<yyyymmdd>-<short-random>
```

So: `e2e-20260720-a4f2`. This gives you a `LIKE 'e2e-%'` cleanup query, makes
accidental production writes obvious in a dashboard, and stops two parallel runs
from colliding.

Never use `test`, `asdf`, `foo`, or `aaa`. They collide with real records, they
are indistinguishable from a user's genuine typo data, and some of them pass
validation that real input would not.

## Emails

Use plus-addressing on a mailbox you control:

```
you+e2e-20260720-a4f2@yourdomain.com
```

Everything routes to one inbox, each run is distinguishable, and it is a
genuinely deliverable address — so signup flows that verify deliverability
behave the way they will in production.

**Never enter an email address belonging to a real person you do not control.**
A signup flow sends mail. So does a password reset, an invite, and an order
confirmation. `@example.com` is reserved and safe when the flow does not need to
receive anything; a disposable-inbox service works when it does.

## Names, addresses, phones

Plausible but obviously synthetic:

| Field | Use | Avoid |
|---|---|---|
| Name | `Ada Testerson` | a real person's name |
| Street | `1 Test Street` | a real residential address |
| Phone | `+1 555 0100`–`+1 555 0199` (reserved for fiction) | a real number — it may be called or texted |
| Company | `E2E Fixtures Ltd` | a real company |

Use the postal format of the country the form expects. A UK postcode in a US
address field tests the validator, not the flow — do that deliberately or not at
all.

## Payment cards

**Only in test mode. Confirm the environment before typing a card number.**

Standard processor test numbers (Stripe and most others accept these):

| Number | Behavior |
|---|---|
| `4242 4242 4242 4242` | Visa, succeeds |
| `5555 5555 5555 4444` | Mastercard, succeeds |
| `4000 0000 0000 0002` | Declined — test the failure path |
| `4000 0000 0000 9995` | Insufficient funds |
| `4000 0025 0000 3155` | Requires 3D Secure authentication |

Any future expiry, any 3-digit CVC. These work only against test-mode API keys;
against live keys they are simply invalid cards, which is a real charge attempt
that fails — not a safe no-op. Confirm test mode first.

**Never enter a real card number.** Not the user's, not your own, not one from a
screenshot.

## Passwords

Use a password that satisfies a strict policy so you are testing the flow rather
than the validator: `E2e-Test-Pw-20260720!`

Do not reuse a password the user has told you, and do not invent one that looks
like a real credential. If a flow needs an existing account, ask for a dedicated
test account rather than personal credentials.

## Boundary values worth trying

Real bugs cluster at the edges. When exploring a form, try:

- Empty required field, and whitespace-only
- Maximum length, and one over
- Unicode and emoji in a name field — `Zoë Ünicode 🧪`
- Leading/trailing whitespace (is it trimmed?)
- `0`, negative, and non-integer in a quantity field
- An apostrophe in a name — `O'Brien` catches naive SQL and escaping bugs
- A future date where a past one is expected, and the reverse
- Two submissions in quick succession — does it double-create?

## Cleanup

Track what you create as you go, and report it at the end:

```
Created during this session:
  - user  e2e-20260720-a4f2@… (id 8831)
  - order #10442
  - uploaded file  e2e-20260720-a4f2.pdf
Cleanup: DELETE FROM users WHERE email LIKE 'you+e2e-20260720-%'
```

If you cannot clean up — no admin access, no delete endpoint — say so plainly
rather than leaving the user to discover the records later. Untracked test data
in a shared staging environment is how the next person's tests start failing for
no visible reason.
