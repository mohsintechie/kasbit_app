/// The portal this app shows. Change ONLY this line if the portal address ever changes (must be https).
const portalUrl = 'https://kasbitportal.kasbit.edu.pk/';

/// Derived automatically from portalUrl: pages on this site open inside the app, everything else opens outside.
final portalHost = Uri.parse(portalUrl).host;
