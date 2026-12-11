#include "CScanShim.h"

#include <string.h>
#include <sys/attr.h>
#include <sys/vnode.h>
#include <time.h>
#include <unistd.h>

// Order matters: getattrlistbulk packs attributes as
// RETURNED_ATTRS, ERROR, then the remaining common attributes in bit order,
// then directory, file, and (with FSOPT_ATTR_CMN_EXTENDED) extended common
// attributes, each in bit order. Only attributes present in the returned
// bitmap occupy space, so parsing must follow that bitmap.

static const attrgroup_t kCommon =
    ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_ERROR | ATTR_CMN_NAME | ATTR_CMN_OBJTYPE |
    ATTR_CMN_MODTIME | ATTR_CMN_FLAGS | ATTR_CMN_FILEID;
static const attrgroup_t kDirectory = ATTR_DIR_MOUNTSTATUS | ATTR_DIR_ALLOCSIZE | ATTR_DIR_DATALENGTH;
static const attrgroup_t kFile = ATTR_FILE_LINKCOUNT | ATTR_FILE_TOTALSIZE | ATTR_FILE_ALLOCSIZE;
static const attrgroup_t kExtended = ATTR_CMNEXT_PRIVATESIZE | ATTR_CMNEXT_CLONEID | ATTR_CMNEXT_EXT_FLAGS;

int exhale_read_entries(int dirfd, void *buffer, size_t bufferSize, bool extended) {
    struct attrlist list;
    memset(&list, 0, sizeof(list));
    list.bitmapcount = ATTR_BIT_MAP_COUNT;
    list.commonattr = kCommon;
    list.dirattr = kDirectory;
    list.fileattr = kFile;
    uint64_t options = 0;
    if (extended) {
        list.forkattr = kExtended;
        options |= FSOPT_ATTR_CMN_EXTENDED;
    }
    return getattrlistbulk(dirfd, &list, buffer, bufferSize, options);
}

// Copies `size` bytes from *field into dst if they fit before `end`.
static bool take(const char **field, const char *end, void *dst, size_t size) {
    if (*field + size > end) return false;
    memcpy(dst, *field, size);
    *field += size;
    return true;
}

const void *exhale_parse_entry(const void *cursor, const void *end, ExhaleEntry *out) {
    const char *entry = (const char *)cursor;
    const char *limit = (const char *)end;
    memset(out, 0, sizeof(*out));

    uint32_t length = 0;
    if (entry + sizeof(length) > limit) return NULL;
    memcpy(&length, entry, sizeof(length));
    if (length < sizeof(uint32_t) + sizeof(attribute_set_t) || entry + length > limit) return NULL;

    const char *entryEnd = entry + length;
    const char *field = entry + sizeof(uint32_t);

    attribute_set_t returned;
    if (!take(&field, entryEnd, &returned, sizeof(returned))) return NULL;

    if (returned.commonattr & ATTR_CMN_ERROR) {
        uint32_t error = 0;
        if (!take(&field, entryEnd, &error, sizeof(error))) return NULL;
        out->error = (int32_t)error;
        out->present |= EXHALE_HAS_ERROR;
    }
    if (returned.commonattr & ATTR_CMN_NAME) {
        const char *refStart = field;
        attrreference_t ref;
        if (!take(&field, entryEnd, &ref, sizeof(ref))) return NULL;
        const char *name = refStart + ref.attr_dataoffset;
        // The name must lie inside this entry and be NUL-terminated.
        if (ref.attr_length > 0 && name >= refStart && name + ref.attr_length <= entryEnd &&
            name[ref.attr_length - 1] == '\0') {
            out->name = name;
            out->present |= EXHALE_HAS_NAME;
        }
    }
    if (returned.commonattr & ATTR_CMN_OBJTYPE) {
        fsobj_type_t type = 0;
        if (!take(&field, entryEnd, &type, sizeof(type))) return NULL;
        switch (type) {
            case VREG: out->kind = EXHALE_KIND_FILE; break;
            case VDIR: out->kind = EXHALE_KIND_DIRECTORY; break;
            case VLNK: out->kind = EXHALE_KIND_SYMLINK; break;
            default: out->kind = EXHALE_KIND_OTHER; break;
        }
        out->present |= EXHALE_HAS_KIND;
    }
    if (returned.commonattr & ATTR_CMN_MODTIME) {
        struct timespec ts;
        if (!take(&field, entryEnd, &ts, sizeof(ts))) return NULL;
        out->modifiedSeconds = (int64_t)ts.tv_sec;
        out->present |= EXHALE_HAS_MODTIME;
    }
    if (returned.commonattr & ATTR_CMN_FLAGS) {
        uint32_t flags = 0;
        if (!take(&field, entryEnd, &flags, sizeof(flags))) return NULL;
        out->bsdFlags = flags;
        out->present |= EXHALE_HAS_BSDFLAGS;
    }
    if (returned.commonattr & ATTR_CMN_FILEID) {
        uint64_t fileID = 0;
        if (!take(&field, entryEnd, &fileID, sizeof(fileID))) return NULL;
        out->fileID = fileID;
        out->present |= EXHALE_HAS_FILEID;
    }

    if (returned.dirattr & ATTR_DIR_MOUNTSTATUS) {
        uint32_t status = 0;
        if (!take(&field, entryEnd, &status, sizeof(status))) return NULL;
        out->mountStatus = status;
        out->present |= EXHALE_HAS_MOUNTSTATUS;
    }
    if (returned.dirattr & ATTR_DIR_ALLOCSIZE) {
        off_t size = 0;
        if (!take(&field, entryEnd, &size, sizeof(size))) return NULL;
        out->allocatedSize = size > 0 ? (uint64_t)size : 0;
        out->present |= EXHALE_HAS_ALLOCATED;
    }
    if (returned.dirattr & ATTR_DIR_DATALENGTH) {
        off_t size = 0;
        if (!take(&field, entryEnd, &size, sizeof(size))) return NULL;
        out->logicalSize = size > 0 ? (uint64_t)size : 0;
        out->present |= EXHALE_HAS_LOGICAL;
    }

    if (returned.fileattr & ATTR_FILE_LINKCOUNT) {
        uint32_t links = 0;
        if (!take(&field, entryEnd, &links, sizeof(links))) return NULL;
        out->linkCount = links;
        out->present |= EXHALE_HAS_LINKCOUNT;
    }
    if (returned.fileattr & ATTR_FILE_TOTALSIZE) {
        off_t size = 0;
        if (!take(&field, entryEnd, &size, sizeof(size))) return NULL;
        out->logicalSize = size > 0 ? (uint64_t)size : 0;
        out->present |= EXHALE_HAS_LOGICAL;
    }
    if (returned.fileattr & ATTR_FILE_ALLOCSIZE) {
        off_t size = 0;
        if (!take(&field, entryEnd, &size, sizeof(size))) return NULL;
        out->allocatedSize = size > 0 ? (uint64_t)size : 0;
        out->present |= EXHALE_HAS_ALLOCATED;
    }

    // With FSOPT_ATTR_CMN_EXTENDED, extended common attributes use the forkattr slot.
    if (returned.forkattr & ATTR_CMNEXT_PRIVATESIZE) {
        off_t size = 0;
        if (!take(&field, entryEnd, &size, sizeof(size))) return NULL;
        out->privateSize = size > 0 ? (uint64_t)size : 0;
        out->present |= EXHALE_HAS_PRIVATESIZE;
    }
    if (returned.forkattr & ATTR_CMNEXT_CLONEID) {
        uint64_t cloneID = 0;
        if (!take(&field, entryEnd, &cloneID, sizeof(cloneID))) return NULL;
        out->cloneID = cloneID;
        out->present |= EXHALE_HAS_CLONEID;
    }
    if (returned.forkattr & ATTR_CMNEXT_EXT_FLAGS) {
        uint64_t flags = 0;
        if (!take(&field, entryEnd, &flags, sizeof(flags))) return NULL;
        out->extendedFlags = flags;
        out->present |= EXHALE_HAS_EXTFLAGS;
    }

    return entryEnd;
}
