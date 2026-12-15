# Auth

Run `bin/module install auth` and `bin/module doctor`. Restart both processes.
The profile sets JWT_ENABLED. Configure OIDC_ISSUER OIDC_AUDIENCE privately.

Use a realm per organization and a deployment with its matching OIDC_ISSUER, OIDC_AUDIENCE=rack-api and DEDICATED_TENANT. Run bin/realm shop https://app.example.org and privately import tmp/shop-realm.json into Keycloak. The file can contain provider secrets. Configure SMTP, social callback URLs, and enable the WebAuthn Passwordless registration action and passkey authenticator in the realm browser flow. Use the hosted account console for sessions, enrollment and sign-out. The browser uses authorization code and PKCE with /callback. Keep the API key on the server.
Create a team group and run bin/invite shop GROUP_UUID EMAIL with a short-lived administrator token. Assign realm roles separately. Configure OIDC_RULES for each privileged scope. Optional client scopes are requestable by any registered user, so only grant safe defaults. API authorization still requires tenant and API key permissions.
