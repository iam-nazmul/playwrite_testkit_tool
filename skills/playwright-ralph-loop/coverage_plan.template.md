# Coverage plan

One line per user-visible flow. The loop takes the first unchecked line each
iteration and stops when none remain — so this file **is** the exit condition.
Write it before starting the loop, and keep each line small enough to be one spec.

Order matters: put foundational flows first (auth, navigation), since later
flows often depend on them being covered and stable.

- [ ] Sign in with valid credentials
- [ ] Sign in with an invalid password shows an error
- [ ] Sign out clears the session
- [ ] Add a product to the cart from the listing page
- [ ] Update quantity in the cart recomputes the total
- [ ] Apply a valid promo code
- [ ] Apply an expired promo code shows an error
- [ ] Checkout with a saved card
- [ ] Checkout with a declined card shows the failure state
- [ ] Order appears in order history after checkout

Bad lines — too big to be one spec, the loop will thrash on them:

- [ ] Test the whole checkout flow
- [ ] Cover the admin panel
- [ ] Make sure everything works on mobile
