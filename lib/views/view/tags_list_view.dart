// ignore_for_file: avoid_print, use_build_context_synchronously, deprecated_member_use

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:multi_select_flutter/multi_select_flutter.dart';
import 'package:multi_select_flutter/util/multi_select_item.dart';
import 'package:provider/provider.dart';
import 'package:whatsapp/models/tags_list_model.dart';
import 'package:whatsapp/utils/app_color.dart';
// import 'package:whatsapp/view_models/lead_list_vm.dart';
import 'package:whatsapp/view_models/tags_list_vm.dart';
import 'package:whatsapp/views/view/tag_add_update_view.dart';

class TagsListView extends StatefulWidget {
  const TagsListView({super.key});

  @override
  State<TagsListView> createState() => _TagsListViewState();
}

class _TagsListViewState extends State<TagsListView> {
  final TextEditingController searchController = TextEditingController();
  String _searchQuery = '';
  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    getTagsList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.pageBgGrey,
      appBar: AppBar(
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: CircleAvatar(
              backgroundColor: AppColor.navBarIconColor,
              child: IconButton(
                icon: const FaIcon(
                  FontAwesomeIcons.add,
                  size: 25,
                  color: Colors.white,
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => TagAddUpdateView(),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back,
              color: Color.fromARGB(255, 255, 255, 255)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        automaticallyImplyLeading: false,
        title: const Text(
          'Tags',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        elevation: 5,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50.0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: TextField(
              controller: searchController,
              onChanged: _searchTags,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search...',
                hintStyle: TextStyle(
                  color: AppColor.textoriconColor.withOpacity(0.6),
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(10),
                border: OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.circular(30),
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: GestureDetector(
                    onTap: () {
                      _showFilterBottomSheet(context);
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      child: Stack(
                        clipBehavior: Clip.none, // ✅ Important: Allow overflow

                        children: [
                          const Positioned(
                            left: 10,
                            top: 10,
                            child: Icon(
                              Icons.filter_list,
                              color: Color.fromARGB(255, 0, 0, 0),
                              size: 22,
                            ),
                          ),
                          if (selectTagList.isNotEmpty)
                            Positioned(
                              right: 0,
                              top: 0,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: const BoxDecoration(
                                  color: AppColor.navBarIconColor,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  selectTagList.length > 9
                                      ? "9+"
                                      : "${selectTagList.length}",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 40),
              ),
            ),
          ),
        ),
      ),
      body: _pageBody(),
    );
  }

  List<TagRecord> allTagsList = [];

  List<TagRecord> tempTagsList = [];

  bool updateLoader = false;

  Future<void> getTagsList() async {
    if (!mounted) return;
    setState(() => updateLoader = true);

    try {
      await Provider.of<TagsListViewModel>(context, listen: false)
          .fetchAllTags();

      final taglistvm = Provider.of<TagsListViewModel>(context, listen: false);
      final fetchedTags = <TagRecord>[];

      for (final viewModel in taglistvm.viewModels) {
        final records = viewModel.model?.records;
        if (records != null) fetchedTags.addAll(records);
      }

      if (!mounted) return;
      setState(() {
        // Master list: never apply search/filter changes to this list.
        tempTagsList = fetchedTags;
        _refreshTagsList(notify: false);
        updateLoader = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => updateLoader = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to load tags. Please try again.'),
        ),
      );
    }
  }

  void _searchTags(String filter) {
    _searchQuery = filter.trim().toLowerCase();
    _refreshTagsList();
  }

  void _refreshTagsList({bool notify = true}) {
    final filteredTags = tempTagsList.where((tag) {
      final matchesStatus = selectTagList.isEmpty ||
          (selectTagList.contains('Active') && tag.status == true) ||
          (selectTagList.contains('Blocked') && tag.status == false);
      final matchesSearch =
          (tag.name ?? '').toLowerCase().contains(_searchQuery);
      return matchesStatus && matchesSearch;
    }).toList();

    if (notify && mounted) {
      setState(() => allTagsList = filteredTags);
    } else {
      allTagsList = filteredTags;
    }
  }

  void _applyFilter(List<String> selectedStatuses) {
    selectTagList = List<String>.from(selectedStatuses);
    _refreshTagsList();
  }

  Widget _pageBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // if (!updateLoader)
        // Padding(
        //   padding: const EdgeInsets.all(8.0),
        //   child: Text('${allTagsList.length} Records Found'),
        // ),
        Expanded(
          child: updateLoader
              ? const Center(child: CircularProgressIndicator())
              : allTagsList.isEmpty
                  ? const Center(
                      child: Text(
                        'No Tags Available',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: allTagsList.length,
                      itemBuilder: (context, index) {
                        final tag = allTagsList[index];
                        return InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => TagAddUpdateView(
                                  tagData: tag,
                                ),
                              ),
                            ).then((_) {
                              // Refresh the list when returning from add/update.
                              if (mounted) getTagsList();
                            });
                          },
                          child: tagRecordList(tag),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget tagRecordList(TagRecord tag) {
    Color statusColor;

    if (tag.status == true) {
      statusColor = Colors.lightBlue.withOpacity(0.7);
    } else {
      statusColor = AppColor.motivationCar1Color;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(
            color: statusColor,
            width: 5,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 5,
            spreadRadius: 3,
            offset: const Offset(2, 4),
          ),
        ],
      ),
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "${tag.name}",
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),

            // tag.autoTagRules!.isEmpty ? Text("Rule : ") :

            tag.autoTagRules!.isEmpty
                ? const SizedBox()
                : const Padding(
                    padding: EdgeInsets.only(top: 8.0, left: 5, bottom: 4),
                    child: Text(
                      "Auto Tag Rules : ",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

            Wrap(
              spacing: 10,
              children: tag.autoTagRules!.map((tag) {
                return Padding(
                  padding: const EdgeInsets.only(top: 1.0),
                  child: Container(
                    decoration: const BoxDecoration(

                        // border: Border.all(

                        //   color: AppColor.navBarIconColor,

                        // ),

                        // color: Colors.blue.withOpacity(0.2),

                        // borderRadius: BorderRadius.circular(4)

                        ),
                    child: Padding(
                      padding: const EdgeInsets.all(2.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          // Icon(

                          //   FontAwesomeIcons.tags,

                          //   size: 12,

                          //   color: AppColor.navBarIconColor,

                          // ),

                          const CircleAvatar(
                            backgroundColor: AppColor.navBarIconColor,
                            radius: 4,
                          ),

                          const SizedBox(
                            width: 5,
                          ),

                          Expanded(
                              child: RichText(
                            text: TextSpan(
                              style:
                                  const TextStyle(fontSize: 12), // base style

                              children: [
                                const TextSpan(
                                  text: 'Keyword: ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black,
                                  ),
                                ),
                                TextSpan(
                                  text: '${tag.keyword ?? ""}  ',
                                  style: const TextStyle(
                                    color: AppColor.navBarIconColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const TextSpan(
                                  text: 'Match: ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black,
                                  ),
                                ),
                                TextSpan(
                                  text: tag.matchType ?? "",
                                  style: const TextStyle(
                                    color: AppColor.navBarIconColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          )),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            // Container(

            //   decoration: BoxDecoration(

            //     borderRadius: BorderRadius.circular(100),

            //     color: Colors.lightBlue.withOpacity(0.7),

            //   ),

            //   child: Padding(

            //     padding:

            //         const EdgeInsets.symmetric(vertical: 4.0, horizontal: 8),

            //     child: Text(

            //       "${model.leadstatus?.isNotEmpty == true ? model.leadstatus : ''}",

            //       style: const TextStyle(

            //         fontSize: 10,

            //         color: Colors.white,

            //       ),

            //     ),

            //   ),

            // ),

            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  List<String> selectTagList = [];

  void _showFilterBottomSheet(BuildContext context) {
    // Selection stays temporary until Apply is pressed.
    List<String> selectedStatuses = List<String>.from(selectTagList);

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: false,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColor.navBarIconColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Tags Status Filter',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  MultiSelectDialogField<String>(
                    items: [
                      MultiSelectItem<String>('Active', 'Active'),
                      MultiSelectItem<String>('Blocked', 'Blocked'),
                    ],
                    title: const Text(
                      'Select Tag Status',
                      style: TextStyle(fontSize: 15),
                    ),
                    buttonText: const Text('Select Tag Status'),
                    searchable: true,
                    dialogWidth: 300,
                    dialogHeight: 250,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey),
                    ),
                    chipDisplay: MultiSelectChipDisplay.none(),
                    initialValue: selectedStatuses,
                    onConfirm: (selected) {
                      setSheetState(() {
                        selectedStatuses = List<String>.from(selected);
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: selectedStatuses.map((status) {
                      return Chip(
                        label: Text(status),
                        deleteIcon: const Icon(Icons.close),
                        onDeleted: () {
                          setSheetState(() => selectedStatuses.remove(status));
                        },
                        backgroundColor: Colors.green.withOpacity(0.2),
                        labelStyle: const TextStyle(color: Colors.green),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            _applyFilter([]);
                            setSheetState(() => selectedStatuses.clear());
                            Navigator.pop(sheetContext);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text('Filters cleared'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColor.navBarIconColor,
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Clear Filters',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: selectedStatuses.isEmpty
                              ? null
                              : () {
                                  _applyFilter(selectedStatuses);
                                  Navigator.pop(sheetContext);
                                  ScaffoldMessenger.of(this.context)
                                      .showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Applied ${selectTagList.length} filter(s)',
                                      ),
                                      backgroundColor: AppColor.navBarIconColor,
                                      duration: const Duration(seconds: 1),
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: selectedStatuses.isEmpty
                                ? Colors.grey.shade400
                                : AppColor.navBarIconColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Apply Filters',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
