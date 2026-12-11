#ifndef EXHALE_CSCANSHIM_H
#define EXHALE_CSCANSHIM_H

// A small, read-only C shim around getattrlistbulk(2).
//
// getattrlistbulk returns a packed, variable-length buffer whose layout depends
// on which attributes the file system actually returned for each entry. Parsing
// it is pointer arithmetic that is clearer and safer in C than in Swift.
//
// Nothing in this file writes to, renames, or removes anything on disk.

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

typedef enum {
    EXHALE_KIND_OTHER = 0,
    EXHALE_KIND_FILE = 1,
    EXHALE_KIND_DIRECTORY = 2,
    EXHALE_KIND_SYMLINK = 3,
} ExhaleEntryKind;

// Bits in ExhaleEntry.present: which fields the file system returned.
enum {
    EXHALE_HAS_NAME          = 1u << 0,
    EXHALE_HAS_KIND          = 1u << 1,
    EXHALE_HAS_FILEID        = 1u << 2,
    EXHALE_HAS_LINKCOUNT     = 1u << 3,
    EXHALE_HAS_BSDFLAGS      = 1u << 4,
    EXHALE_HAS_MODTIME       = 1u << 5,
    EXHALE_HAS_LOGICAL       = 1u << 6,
    EXHALE_HAS_ALLOCATED     = 1u << 7,
    EXHALE_HAS_PRIVATESIZE   = 1u << 8,
    EXHALE_HAS_CLONEID       = 1u << 9,
    EXHALE_HAS_EXTFLAGS      = 1u << 10,
    EXHALE_HAS_MOUNTSTATUS   = 1u << 11,
    EXHALE_HAS_ERROR         = 1u << 12,
};

// Extended flags (ATTR_CMNEXT_EXT_FLAGS), mirrored from <sys/stat.h>.
enum {
    EXHALE_EF_MAY_SHARE_BLOCKS  = 0x00000001,
    EXHALE_EF_SHARES_ALL_BLOCKS = 0x00000040,
};

// Mirrored from <sys/attr.h> DIR_MNTSTATUS_MNTPOINT.
enum { EXHALE_DIR_MNTSTATUS_MNTPOINT = 0x00000001 };

typedef struct {
    // NUL-terminated UTF-8 name. Points into the caller's buffer and is only
    // valid until the buffer is reused.
    const char *name;
    uint32_t present;
    int32_t error;            // ATTR_CMN_ERROR, 0 if none
    uint32_t kind;            // ExhaleEntryKind
    uint32_t linkCount;
    uint32_t bsdFlags;
    uint32_t mountStatus;
    uint64_t fileID;
    int64_t modifiedSeconds;
    uint64_t logicalSize;     // files: ATTR_FILE_TOTALSIZE; dirs: ATTR_DIR_DATALENGTH
    uint64_t allocatedSize;   // files: ATTR_FILE_ALLOCSIZE; dirs: ATTR_DIR_ALLOCSIZE
    uint64_t privateSize;     // ATTR_CMNEXT_PRIVATESIZE: bytes not shared with clones
    uint64_t cloneID;         // ATTR_CMNEXT_CLONEID
    uint64_t extendedFlags;   // ATTR_CMNEXT_EXT_FLAGS
} ExhaleEntry;

// Reads the next batch of entries from an open directory descriptor into
// `buffer`. Returns the number of entries (0 at the end of the directory),
// or -1 with errno set.
//
// When `extended` is true, APFS clone and private-size attributes are
// requested via FSOPT_ATTR_CMN_EXTENDED. Some file systems reject that with
// EINVAL; callers should retry with `extended = false`.
int exhale_read_entries(int dirfd, void *buffer, size_t bufferSize, bool extended);

// Parses one entry starting at `cursor` into `out` and returns a pointer to
// the next entry. `end` bounds the read; returns NULL if the entry is malformed.
const void *exhale_parse_entry(const void *cursor, const void *end, ExhaleEntry *out);

#endif
