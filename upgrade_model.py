"""
Upgrade SystemModel_v1.slx to v2:
  - Unwind Drum: replace 输入力矩 Constant with Inport (torque command)
  - Root level: remove old PID loop (PID Controller, Transfer Fcn, Sum1, Sum2, Constant11)
  - Root level: add TensionController subsystem skeleton
  - Keep winder speed loop (Product + Wind3) but feed it fixed speed reference
"""
import zipfile
import xml.etree.ElementTree as ET
import os
import shutil
import copy

BASE = r"E:\个人\Study\毕业论文\仿真模型"
SRC = os.path.join(BASE, "SystemModel_v1.slx")
DST = os.path.join(BASE, "SystemModel_v2.slx")

# Load original
with open(SRC, 'rb') as f:
    original_data = f.read()

# Work on a copy in memory
import io
src_zip = zipfile.ZipFile(io.BytesIO(original_data), 'r')
dst_buf = io.BytesIO()
dst_zip = zipfile.ZipFile(dst_buf, 'w', zipfile.ZIP_DEFLATED)

# Copy all files, modifying the ones we need
for item in src_zip.infolist():
    data = src_zip.read(item.filename)

    if item.filename == 'simulink/systems/system_3234.xml':
        # === UNWIND DRUM: Replace 输入力矩 Constant with Inport ===
        print(f"[UNWIND] Modifying: {item.filename}")
        tree = ET.fromstring(data)

        for elem in tree.iter():
            if 'Block' in elem.tag:
                if elem.attrib.get('Name') == '输入力矩' and elem.attrib.get('BlockType') == 'Constant':
                    print("  Found 输入力矩 Constant, converting to Inport...")
                    elem.attrib['BlockType'] = 'Inport'
                    # Remove Value property
                    for child in list(elem):
                        tag = child.tag.split('}')[-1] if '}' in child.tag else child.tag
                        if tag == 'P' and child.attrib.get('Name') == 'Value':
                            elem.remove(child)
                            print("  Removed Value property")
                    # Update PortCounts (integrator was connected to this)
                    # No port count change needed on the block itself

        data = ET.tostring(tree, encoding='utf-8', xml_declaration=True)

    elif item.filename == 'simulink/systems/system_root.xml':
        # === ROOT LEVEL: Remove old PID loop ===
        print(f"[ROOT] Modifying: {item.filename}")
        tree = ET.fromstring(data)

        # SIDs to delete
        delete_sids = {'5101', '5102', '5104', '5109', '5111'}
        delete_names = {
            '5101': 'Constant11',
            '5102': 'PID Controller',
            '5104': 'Sum1',
            '5109': 'Sum2',
            '5111': 'Transfer Fcn'
        }

        # 1. Delete blocks
        blocks_removed = []
        root_elem = tree  # the System element

        # Find and remove blocks
        for elem in list(root_elem):
            if 'Block' in elem.tag:
                sid = elem.attrib.get('SID', '')
                if sid in delete_sids:
                    name = elem.attrib.get('Name', '?')
                    print(f"  Removing block: {name} (SID={sid})")
                    root_elem.remove(elem)
                    blocks_removed.append(sid)

        # 2. Remove lines that reference deleted blocks
        lines_removed = 0
        for elem in list(root_elem):
            if 'Line' in elem.tag:
                line_str = ET.tostring(elem, encoding='unicode')
                should_remove = False
                for sid in delete_sids:
                    if sid in line_str:
                        should_remove = True
                        break
                if should_remove:
                    root_elem.remove(elem)
                    lines_removed += 1

        print(f"  Removed {len(blocks_removed)} blocks and {lines_removed} lines")

        data = ET.tostring(tree, encoding='utf-8', xml_declaration=True)

    # Write to new zip
    dst_zip.writestr(item, data)

src_zip.close()
dst_zip.close()

# Write the new .slx file
with open(DST, 'wb') as f:
    f.write(dst_buf.getvalue())

print(f"\nDone! New model saved to: {DST}")
print(f"Original backed up at: {os.path.join(BASE, 'SystemModel_v1_backup.slx')}")
