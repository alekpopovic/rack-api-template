# Delivery

Install notifications. Construct RackApi::Notifications.new(tenant, channels: adapters). Resolve addresses inside the trusted adapter, always within that tenant. Inbox is the only default. Call preferences(user, ["inbox","email"]), deliver(user, text), inbox(user) and stats. Store preferences before delivery. Failures are returned per channel so callers can retry only failed targets.

Build each adapter with RackApi::Notifications.provider(channel, client, path, recipient_lookup). Supply a preauthenticated Faraday client with bounded timeouts, JSON request and response middleware for slack, discord, telegram, teams and fcm. Use URL-encoded requests for Twilio sms and set SMS_FROM. Use a dedicated tenant webhook for Discord and Teams. For browser push provide a callable using your VAPID sender and verified subscriptions. For email use a callable that invokes Resources#email and deliver!. Edit a trusted HTML file with {{message}} in a text node and render with Notifications.html(template, text).

Set RackApi::Notifications.dispatcher to a callable loading a durable event by globally unique ID, resolving its tenant and handling failed channels. Schedule RackApi::NotificationJob.perform_at(time, event_id). Never include addresses, content or credentials in job arguments.
