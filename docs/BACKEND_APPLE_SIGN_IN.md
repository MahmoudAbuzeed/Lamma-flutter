# Backend handoff for native iOS Sign in with Apple

Please complete Sign in with Apple for Lamma’s iOS app. The iOS bundle ID and expected token audience are `app.lamma.lamma`. The Apple Developer Team ID is `QD4C9C7B75`. Earlier iOS builds call `POST /auth/apple/mobile` with `identityToken` and optional `fullName`, `guestUserId`, and `ageConfirmed`.

## 1. Publish the mobile contract

The updated iOS client expects an unauthenticated `POST /auth/apple/challenge` with no body. Return a JSON object with two nonempty strings, for example `{"challengeId":"example-id","nonce":"example-nonce"}`. Issue fresh values per attempt. The client passes `nonce` to Apple verbatim. Supply the exact value you expect in the signed token’s nonce claim, including any server-side hashing or encoding.

After Apple authorizes the user, the app posts `challengeId`, `authorizationCode`, and `identityToken` together to `POST /auth/apple/mobile`. The existing optional fields and guest bearer behavior still apply. Deploy and confirm this contract before releasing the updated client. Coordinate enforcement for older installed builds.

## 2. Verify identity and issue the Lamma session

Verify the identity token’s signature using Apple’s public keys. Check the issuer (`https://appleid.apple.com`), audience (`app.lamma.lamma`), expiry, and the nonce bound to the challenge. Consume the challenge once. Identify the user by Apple’s verified `sub`. Support Hide My Email and returning users whose full name is absent. Preserve the existing guest-upgrade bearer check and age-confirmation behavior. [Apple token verification](https://developer.apple.com/documentation/signinwithapple/verifying-a-user)

## 3. Exchange the authorization code and support account deletion

Confirm the backend can access the Apple Key ID and the corresponding `.p8` private key through its secret manager. Generate the Apple client secret server-side, exchange the single-use authorization code, and securely store the refresh token against the verified Apple identity. Integrate revocation into the existing `DELETE /auth/account` flow, including a recovery path for older accounts that have no stored refresh token. [Apple account deletion and revocation](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple)

## 4. Hand off to mobile

Share the endpoint paths, request and response examples, nonce convention, error codes, and staging rollout status. Verify first login, returning login, guest upgrade, rejection of a reused challenge or wrong audience, and account deletion. The mobile changes are in place. Once staging supports this contract, verify the end-to-end flow on a real iPhone through TestFlight.
