# Troubleshooting

## Xcode cannot resolve the package

- Confirm the URL is
  `https://github.com/0bugs-hq/bug-reporter-ios-spm`.
- If the repository is private, sign into an authorized GitHub account under
  **Xcode > Settings > Accounts**.
- During the pilot, select the exact `0.0.1` version.
- Confirm the authorized GitHub account can see the private `0.0.1` tag.
- In CI, use a repository-scoped read-only credential or GitHub App.
- Reset package caches only after checking access and the dependency rule.

## The shake gesture does not open 0bugs

- Confirm `ZeroBugsReporter.configure` ran before the shake.
- Confirm the app has an active foreground window and no 0bugs sheet is already
  presented.
- Shake reporting may have been disabled using the toggle in the report-type
  selector.
- In Simulator, use **Device > Shake**.
- Verify the integration independently with
  `ZeroBugsReporter.presentBugReportForm(completion: nil)`.

## “Could not connect to the server”

- Confirm the URL includes the full `/api/reports` path.
- From Simulator, `127.0.0.1` refers to the development Mac.
- From a physical device, `127.0.0.1` refers to the device. Use a reachable LAN
  or HTTPS endpoint instead.
- Confirm the API listens on a non-loopback interface for physical-device use.
- Confirm the Mac and device are on the same network and firewall rules allow
  the API process.
- Check the host app's Debug-only local-network and App Transport Security
  settings when using cleartext HTTP.

## The server returns 401 or 403

- Confirm the key belongs to the same iOS project being viewed in the admin.
- Confirm the key has not been revoked or rotated.
- Confirm the organization and project are active.
- Never substitute a dashboard token, user JWT, organization ID, or another
  tenant's project key.

## The report was sent but is not visible

- Open the project associated with the submitted key.
- Select the iOS platform.
- Clear date, status, archive, tag, app-version, and device filters.
- Search using a unique phrase from the description.
- Confirm the submission received a success response before dismissing the
  form.

## The screenshot is missing

- Open the form while the app has an active foreground scene and key window.
- Do not present the form during application launch before the first window is
  visible.
- Confirm the user did not remove the captured image before sending.
- Verify the report detail rather than relying only on the queue summary.
- Check that the API storage backend can persist and serve uploaded images.

## Logs are missing

- Add application entries with `ZeroBugsReporter.log` before opening the form.
- Configure network logging before constructing the URLSession.
- Ensure the request does not match an excluded domain or path.
- Localhost traffic and 0bugs ingestion traffic are intentionally excluded from
  automatic interception.
- Calling `clearAllLogs` removes the current in-memory history.

## A submission is rejected for size or file type

- Keep screenshots below 5 MB each.
- Use no more than three screenshots and three text or JSON attachments for the
  hosted pilot.
- Keep the complete request below 20 MB.
- Prefer `.txt` and `.json` diagnostics and avoid archives or executable data.

## Collect a reproducible test report

Use a non-production project key, a synthetic email, and a unique description.
Submit from the affected device type, then record:

- App version and build
- iOS version and device model
- Endpoint environment, without the project-key value
- HTTP status or visible error
- Whether the report and screenshot appear in the correct project

Do not paste project keys, authorization headers, customer report bodies, or
screenshots into public issues.
