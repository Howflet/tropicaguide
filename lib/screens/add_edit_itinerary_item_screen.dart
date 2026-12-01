import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/itinerary_item.dart';
import '../models/trip_summary.dart';
import '../services/itinerary_service.dart';
import '../theme/tropica_theme.dart';

class AddEditItineraryItemScreen extends StatefulWidget {
  final TripSummary trip;
  final ItineraryService itineraryService;
  final String actorUid;
  final DateTime initialDate;
  final ItineraryItem? existingItem;

  const AddEditItineraryItemScreen({
    super.key,
    required this.trip,
    required this.itineraryService,
    required this.actorUid,
    required this.initialDate,
    this.existingItem,
  });

  @override
  State<AddEditItineraryItemScreen> createState() =>
      _AddEditItineraryItemScreenState();
}

class _AddEditItineraryItemScreenState
    extends State<AddEditItineraryItemScreen> {
  static const List<String> _categories = [
    'Beach & Water',
    'Local Food',
    'History & Culture',
    'Outdoor Adventure',
    'Sightseeing',
    'Nightlife',
    'Photography',
  ];

  late DateTime _selectedDate;
  late TextEditingController _titleController;
  late TextEditingController _locationController;
  late TextEditingController _startController;
  late TextEditingController _endController;
  late TextEditingController _costController;
  late TextEditingController _photoFileController;
  late String _selectedCategory;
  String? _photoUrl;
  double? _localUploadProgress;
  String? _errorMessage;

  bool get _isEditing => widget.existingItem != null;

  @override
  void initState() {
    super.initState();
    final item = widget.existingItem;
    _selectedDate = item?.date ?? widget.initialDate;
    _titleController = TextEditingController(text: item?.title ?? '');
    _locationController = TextEditingController(text: item?.location ?? '');
    _startController = TextEditingController(
      text: ItineraryItem.formatMinutes(item?.startMinutes ?? 10 * 60),
    );
    _endController = TextEditingController(
      text: ItineraryItem.formatMinutes(item?.endMinutes ?? 11 * 60 + 30),
    );
    _costController = TextEditingController(
      text: (item?.estimatedCost ?? 25.0).toStringAsFixed(0),
    );
    _photoFileController = TextEditingController(text: 'sunset_beach.jpg');
    _selectedCategory = item?.category ?? _categories.first;
    _photoUrl = item?.photoUrl;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _startController.dispose();
    _endController.dispose();
    _costController.dispose();
    _photoFileController.dispose();
    super.dispose();
  }

  Future<void> _simulateStorageUpload() async {
    setState(() {
      _errorMessage = null;
    });

    final fileName = _photoFileController.text.trim();
    final lower = fileName.toLowerCase();
    final validImage = lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
    if (fileName.isEmpty || !validImage) {
      setState(() {
        _errorMessage =
            'Only image files (.jpg, .png, .webp) are allowed by Cloud Storage rules.';
      });
      return;
    }

    if (_isEditing) {
      try {
        final uploadedUrl =
            await widget.itineraryService.uploadItemPhotoWithProgress(
          trip: widget.trip,
          actorUid: widget.actorUid,
          itemId: widget.existingItem!.itemId,
          fileName: fileName,
        );
        if (!mounted) return;
        setState(() {
          _photoUrl = uploadedUrl;
        });
      } on ItineraryException catch (e) {
        setState(() {
          _errorMessage = e.message;
        });
      }
      return;
    }

    for (final step in const [0.25, 0.6, 0.9, 1.0]) {
      setState(() {
        _localUploadProgress = step;
      });
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }

    if (!mounted) return;
    setState(() {
      _localUploadProgress = null;
      _photoUrl =
          'https://storage.googleapis.com/tropicaguide-mad26.firebasestorage.app/trips/${widget.trip.tripId}/$fileName';
    });
  }

  Future<void> _saveItem() async {
    setState(() {
      _errorMessage = null;
    });

    final startMinutes = ItineraryItem.parseTimeInput(_startController.text);
    final endMinutes = ItineraryItem.parseTimeInput(_endController.text);
    if (startMinutes == null || endMinutes == null) {
      setState(() {
        _errorMessage = 'Enter times in HH:MM AM/PM or 24-hour HH:MM format.';
      });
      return;
    }

    final cost = double.tryParse(_costController.text.trim()) ?? -1;
    try {
      if (_isEditing) {
        await widget.itineraryService.updateItineraryItem(
          trip: widget.trip,
          actorUid: widget.actorUid,
          itemId: widget.existingItem!.itemId,
          date: _selectedDate,
          title: _titleController.text,
          location: _locationController.text,
          category: _selectedCategory,
          startMinutes: startMinutes,
          endMinutes: endMinutes,
          estimatedCost: cost,
          photoUrl: _photoUrl,
        );
      } else {
        await widget.itineraryService.addItineraryItem(
          trip: widget.trip,
          actorUid: widget.actorUid,
          date: _selectedDate,
          title: _titleController.text,
          location: _locationController.text,
          category: _selectedCategory,
          startMinutes: startMinutes,
          endMinutes: endMinutes,
          estimatedCost: cost,
          photoUrl: _photoUrl,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ItineraryException catch (e) {
      setState(() {
        _errorMessage = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripDays = widget.itineraryService.tripDays(widget.trip);
    final dayFormat = DateFormat('EEE, MMM d');
    final serviceProgress = _isEditing
        ? widget.itineraryService
            .uploadProgressFor(widget.existingItem!.itemId)
        : null;
    final activeProgress = serviceProgress ?? _localUploadProgress;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit Dated Itinerary Item' : 'Add Dated Itinerary Item',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_errorMessage != null) ...[
            Container(
              key: const Key('itinerary_form_error_banner'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade300),
              ),
              child: Text(
                _errorMessage!,
                style: TextStyle(
                  color: Colors.red.shade900,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<DateTime>(
            key: const Key('itinerary_date_selector'),
            initialValue: tripDays.firstWhere(
              (d) => ItineraryItem.isSameCalendarDay(d, _selectedDate),
              orElse: () => tripDays.first,
            ),
            decoration: const InputDecoration(
              labelText: 'Trip Day',
              prefixIcon: Icon(Icons.calendar_today_outlined),
            ),
            items: [
              for (var i = 0; i < tripDays.length; i++)
                DropdownMenuItem(
                  value: tripDays[i],
                  child: Text('Day ${i + 1} · ${dayFormat.format(tripDays[i])}'),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _selectedDate = value;
                });
              }
            },
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('itinerary_title_input'),
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Activity Title',
              hintText: 'e.g.,Vizcaya Museum & Gardens',
              prefixIcon: Icon(Icons.event_note_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('itinerary_location_input'),
            controller: _locationController,
            decoration: const InputDecoration(
              labelText: 'Location / Address',
              hintText: 'e.g., 3251 S Miami Ave, Miami',
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('itinerary_category_dropdown'),
            initialValue: _categories.contains(_selectedCategory)
                ? _selectedCategory
                : _categories.first,
            decoration: const InputDecoration(
              labelText: 'Category',
              prefixIcon: Icon(Icons.category_outlined),
            ),
            items: _categories
                .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _selectedCategory = value;
                });
              }
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('itinerary_start_time_input'),
                  controller: _startController,
                  decoration: const InputDecoration(
                    labelText: 'Start Time',
                    hintText: '10:00 AM',
                    prefixIcon: Icon(Icons.access_time),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('itinerary_end_time_input'),
                  controller: _endController,
                  decoration: const InputDecoration(
                    labelText: 'End Time',
                    hintText: '11:30 AM',
                    prefixIcon: Icon(Icons.access_time_filled),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('itinerary_cost_input'),
            controller: _costController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Estimated Cost per Person (\$)',
              prefixIcon: Icon(Icons.attach_money),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.cloud_upload_outlined,
                        color: TropicaTheme.oceanTeal,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Trip Photo Upload (Cloud Storage)',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('storage_file_name_input'),
                          controller: _photoFileController,
                          decoration: const InputDecoration(
                            labelText: 'Image Filename (.jpg / .png)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        key: const Key('upload_photo_button'),
                        onPressed: _simulateStorageUpload,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Upload'),
                      ),
                    ],
                  ),
                  if (activeProgress != null) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      key: const Key('storage_upload_progress_bar'),
                      value: activeProgress,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Uploading to Cloud Storage: ${(activeProgress * 100).toStringAsFixed(0)}%',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (_photoUrl != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const Key('uploaded_photo_badge'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TropicaTheme.sandCream,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle,
                            color: TropicaTheme.oceanTeal,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Attached: $_photoUrl',
                              style: Theme.of(context).textTheme.bodySmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            key: const Key('save_itinerary_item_button'),
            onPressed: _saveItem,
            icon: const Icon(Icons.check),
            label: Text(
              _isEditing ? 'Save Changes' : 'Add to Dated Itinerary',
            ),
          ),
        ],
      ),
    );
  }
}
