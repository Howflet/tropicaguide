import 'package:flutter/material.dart';

import '../models/trip_summary.dart';
import '../services/auth_service.dart';
import '../theme/tropica_theme.dart';

class MembersInvitationsScreen extends StatefulWidget {
  final TripSummary trip;
  final AuthService authService;

  const MembersInvitationsScreen({
    super.key,
    required this.trip,
    required this.authService,
  });

  @override
  State<MembersInvitationsScreen> createState() =>
      _MembersInvitationsScreenState();
}

class _MembersInvitationsScreenState extends State<MembersInvitationsScreen> {
  final _inviteEmailController = TextEditingController();
  String _selectedRole = 'editor';
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _inviteEmailController.dispose();
    super.dispose();
  }

  void _inviteMember(TripSummary activeTrip, String actorUid) {
    setState(() {
      _statusMessage = null;
      _isError = false;
    });
    try {
      final email = _inviteEmailController.text.trim();
      widget.authService.inviteMemberToTrip(
        tripId: activeTrip.tripId,
        actorUid: actorUid,
        email: email,
        role: _selectedRole,
      );
      _inviteEmailController.clear();
      setState(() {
        _statusMessage =
            'Invited $email to ${activeTrip.title} with ${_selectedRole.toUpperCase()} role.';
        _isError = false;
      });
    } on AuthException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    }
  }

  void _changeMemberRole({
    required TripSummary activeTrip,
    required String actorUid,
    required String targetUid,
    required String newRole,
  }) {
    try {
      widget.authService.updateTripMemberRole(
        tripId: activeTrip.tripId,
        actorUid: actorUid,
        targetUid: targetUid,
        newRole: newRole,
      );
      setState(() {
        _statusMessage =
            'Updated ${widget.authService.displayNameForUid(targetUid)} to ${newRole.toUpperCase()}.';
        _isError = false;
      });
    } on AuthException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.authService,
      builder: (context, _) {
        final activeTrip =
            widget.authService.tripById(widget.trip.tripId) ?? widget.trip;
        final actorUid =
            widget.authService.currentProfile?.uid ?? 'uid-howard';
        final canInvite = activeTrip.canEdit(actorUid);
        final isOwner = activeTrip.isOwner(actorUid);

        return ListView(
          key: const Key('members_scroll_list'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            if (_statusMessage != null)
              Container(
                key: Key(
                  _isError
                      ? 'members_error_banner'
                      : 'members_status_banner',
                ),
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: _isError ? Colors.red.shade50 : Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        _isError ? Colors.red.shade300 : Colors.teal.shade300,
                  ),
                ),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color:
                        _isError ? Colors.red.shade900 : Colors.teal.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Invite Trip Collaborators & Role Controls',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Owners and Editors can edit itinerary items, checklists, and packing lists. Viewers have read-only access.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (canInvite) ...[
                      const Divider(height: 20),
                      TextField(
                        key: const Key('invite_member_email_input'),
                        controller: _inviteEmailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Collaborator Email',
                          hintText: 'e.g., jordan@tropicaguide.app',
                          prefixIcon: Icon(Icons.person_add_alt_1_outlined),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const Key('invite_member_role_dropdown'),
                              initialValue: _selectedRole,
                              decoration: const InputDecoration(
                                labelText: 'Permission Role',
                                prefixIcon: Icon(Icons.security_outlined),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'editor',
                                  child: Text('Editor (Can Edit)'),
                                ),
                                DropdownMenuItem(
                                  value: 'viewer',
                                  child: Text('Viewer (Read-Only)'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() {
                                    _selectedRole = value;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            key: const Key('send_trip_invite_button'),
                            onPressed: () =>
                                _inviteMember(activeTrip, actorUid),
                            icon: const Icon(Icons.send_outlined),
                            label: const Text('Invite'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ...activeTrip.memberIds.map((memberUid) {
              final role = activeTrip.roleFor(memberUid);
              final name = widget.authService.displayNameForUid(memberUid);
              final profile = widget.authService.profiles[memberUid];
              final isMemberOwner = memberUid == activeTrip.ownerId;

              return Card(
                key: Key('member_card_$memberUid'),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isMemberOwner
                        ? TropicaTheme.oceanTeal
                        : TropicaTheme.lagoonMint.withValues(alpha: 0.4),
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'M',
                      style: TextStyle(
                        color: isMemberOwner
                            ? Colors.white
                            : TropicaTheme.deepNavy,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${profile?.email ?? memberUid} · Preferences: ${(profile?.preferences ?? const ['Beach & Water']).join(", ")}',
                  ),
                  trailing: (isOwner && !isMemberOwner)
                      ? DropdownButton<String>(
                          key: Key('member_role_dropdown_$memberUid'),
                          value: role,
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(
                              value: 'editor',
                              child: Text('EDITOR'),
                            ),
                            DropdownMenuItem(
                              value: 'viewer',
                              child: Text('VIEWER'),
                            ),
                          ],
                          onChanged: (nextRole) {
                            if (nextRole != null) {
                              _changeMemberRole(
                                activeTrip: activeTrip,
                                actorUid: actorUid,
                                targetUid: memberUid,
                                newRole: nextRole,
                              );
                            }
                          },
                        )
                      : Chip(
                          label: Text(role.toUpperCase()),
                          visualDensity: VisualDensity.compact,
                        ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
