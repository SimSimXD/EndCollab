import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../../services/app_localizations.dart';
import 'addRefillAlert.dart';
import '../medicationModel.dart';

class MedDescriptionPage extends StatefulWidget {
  final Medication medication;
  final String? targetUserId;

  const MedDescriptionPage({super.key, required this.medication, this.targetUserId});

  @override
  State<MedDescriptionPage> createState() => _MedDescriptionPageState();
}

class _MedDescriptionPageState extends State<MedDescriptionPage> {
  final TextEditingController descriptionCtrl = TextEditingController();
  File? imageFile;
  final ImagePicker _picker = ImagePicker();

  final List<IconData> medicineIcons = [
    Icons.local_hospital,
    Icons.medical_services,
    Icons.healing,
    Icons.local_pharmacy,
  ];

  final List<Color> medicineColors = [
    Colors.blue,
    Colors.red,
    Colors.green,
    Colors.orange,
  ];

  IconData? selectedIcon;
  Color? selectedColor;
  bool _hasEnteredContent=false;

  void _checkIfContentEntered() {
    final hasContent = descriptionCtrl.text.trim().isNotEmpty ||
        imageFile != null ||
        selectedIcon != null ||
        selectedColor != null;

    if (_hasEnteredContent != hasContent) {
      setState(() {
        _hasEnteredContent = hasContent;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    descriptionCtrl.addListener(_checkIfContentEntered);
  }

  Future<void> pickImage(ImageSource source) async {
    final XFile? pickedFile =
    await _picker.pickImage(source: source, imageQuality: 70);

    if (pickedFile != null) {
      setState(() {
        imageFile = File(pickedFile.path);
      });
      _checkIfContentEntered();
    }
  }

  Widget iconSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.translate('choose_icon'),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Row(
          children: medicineIcons.map((icon) {
            bool isSelected = icon == selectedIcon;
            return GestureDetector(
              onTap: () {
                setState(() => selectedIcon = icon);
                _checkIfContentEntered();
              },
              child: Container(
                margin: const EdgeInsets.only(right: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.grey.shade300 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 36),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget colorSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.translate('choose_color'),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Row(
          children: medicineColors.map((color) {
            bool isSelected = color == selectedColor;
            return GestureDetector(
              onTap: () {
                setState(() => selectedColor = color);
                _checkIfContentEntered();
              },
              child: Container(
                margin: const EdgeInsets.only(right: 12),
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: isSelected
                      ? Border.all(width: 4, color: Colors.black)
                      : null,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  void saveToMedication() {
    final trimmedDesc = descriptionCtrl.text.trim();
    widget.medication.description = trimmedDesc.isEmpty ? null : trimmedDesc;
    widget.medication.icon = selectedIcon?.codePoint;
    widget.medication.color = selectedColor?.value;

    if (imageFile != null) {
      widget.medication.imagePath = imageFile!.path;
    }
  }

  void _showValidationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 40,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('no_content_title'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                height: 1.2,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppLocalizations.of(context)!.translate('no_content_msg'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[700],
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              elevation: 0,
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('ok'),
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2E96B2),
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.arrow_back_ios_new,
                            color: Color(0xFF2E96B2),
                            size: 28,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          widget.medication.name ?? AppLocalizations.of(context)!.translate('medicine_fallback_name'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.visible,
                        ),
                      ),
                      // Invisible container to balance the row
                      Opacity(
                        opacity: 0,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: IconButton(
                            onPressed: null,
                            icon: const Icon(
                              Icons.arrow_back_ios_new,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Text(
                    AppLocalizations.of(context)!.translate('description_wizard_title'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                ],
              ),
            ),
          ),

          Expanded(
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(30),
                  topRight: Radius.circular(30),
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(30),
                  topRight: Radius.circular(30),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              iconSelector(),
                              const SizedBox(height: 16),
                              colorSelector(),
                              const SizedBox(height: 20),

                              // description field
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: TextField(
                                  controller: descriptionCtrl,
                                  maxLines: 4,
                                  style: const TextStyle(fontSize: 18),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.deny(RegExp(r'^\s+')),
                                  ],
                                  decoration: InputDecoration(
                                    hintText: AppLocalizations.of(context)!.translate('description_hint_optional'),
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),

                              const SizedBox(height: 20),

                              // photo picker
                              GestureDetector(
                                onTap: () {
                                  showModalBottomSheet(
                                    context: context,
                                    builder: (context) => SizedBox(
                                      height: 120,
                                      child: Column(
                                        children: [
                                          ListTile(
                                            leading: const Icon(Icons.camera_alt),
                                            title: Text(AppLocalizations.of(context)!.translate('take_photo'), style: TextStyle(fontSize: 18)),
                                            onTap: () {
                                              Navigator.pop(context);
                                              pickImage(ImageSource.camera);
                                            },
                                          ),
                                          ListTile(
                                            leading: const Icon(Icons.photo_library),
                                            title: Text(AppLocalizations.of(context)!.translate('choose_from_gallery'), style: TextStyle(fontSize: 18)),
                                            onTap: () {
                                              Navigator.pop(context);
                                              pickImage(ImageSource.gallery);
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  height: 220,
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.grey.shade300),
                                    image: imageFile != null
                                        ? DecorationImage(
                                            image: FileImage(imageFile!),
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                  ),
                                  child: imageFile == null
                                      ? Center(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              const Icon(Icons.camera_alt_outlined,
                                                  size: 40, color: Colors.grey),
                                              const SizedBox(height: 10),
                                              Text(
                                                AppLocalizations.of(context)!.translate('take_photo_or_upload'),
                                                style: TextStyle(
                                                  color: Colors.grey,
                                                  fontSize: 18,
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      : null,
                                ),
                              ),

                              const SizedBox(height: 30),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Buttons row
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                saveToMedication();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => MedRefillPage(
                                      medication: widget.medication,
                                      targetUserId: widget.targetUserId,
                                    ),
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Color(0xFF2E96B2), width: 2),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                AppLocalizations.of(context)!.translate('skip'),
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Color(0xFF2E96B2),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _hasEnteredContent ? () {
                                saveToMedication();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => MedRefillPage(
                                      medication: widget.medication,
                                      targetUserId: widget.targetUserId,
                                    ),
                                  ),
                                );
                              } : _showValidationDialog,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _hasEnteredContent 
                                    ? const Color(0xFF2E96B2) 
                                    : Colors.grey.shade400,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                AppLocalizations.of(context)!.translate('next'),
                                style: TextStyle(
                                  fontSize: 18,
                                  color: _hasEnteredContent ? Colors.white : Colors.grey.shade700,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
