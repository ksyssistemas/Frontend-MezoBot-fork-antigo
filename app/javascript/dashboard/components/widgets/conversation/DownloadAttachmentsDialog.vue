<script setup>
/* global axios */
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ConversationApi from 'dashboard/api/inbox/conversation';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { formatBytes } from 'shared/helpers/FileHelper';
import { buildZip } from 'dashboard/helper/zipStore';

const props = defineProps({
  conversationId: {
    type: [Number, String],
    required: true,
  },
});

const { t, locale } = useI18n();

const SKIPPED_TYPES = ['location', 'fallback', 'contact'];
const PERIODS = ['ALL', 'TODAY', 'LAST_7_DAYS', 'LAST_30_DAYS'];

const dialogRef = ref(null);
const attachments = ref([]);
const selected = ref(new Set());
const period = ref('ALL');
const isLoading = ref(false);
const isDownloading = ref(false);
const progress = ref(0);

const pad = n => String(n).padStart(2, '0');

const fileNameFromUrl = url => {
  const last = decodeURIComponent(url.split('?')[0].split('/').pop() || '');
  return last.replace(/[\\/:*?"<>|]/g, '_') || 'arquivo';
};

const zipName = (item, used) => {
  const d = new Date(item.created_at * 1000);
  const stamp = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}_${pad(d.getHours())}-${pad(d.getMinutes())}-${pad(d.getSeconds())}`;
  const base = `${stamp}_${item.fileName}`;
  let name = base;
  let n = 2;
  while (used.has(name)) {
    const dot = base.lastIndexOf('.');
    name =
      dot > 0
        ? `${base.slice(0, dot)} (${n})${base.slice(dot)}`
        : `${base} (${n})`;
    n += 1;
  }
  used.add(name);
  return name;
};

const dayKey = ts => {
  const d = new Date(ts * 1000);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

const groups = computed(() => {
  const byDay = new Map();
  attachments.value.forEach(item => {
    const key = dayKey(item.created_at);
    if (!byDay.has(key)) {
      byDay.set(key, {
        key,
        label: new Date(item.created_at * 1000).toLocaleDateString(
          locale.value.replace('_', '-'),
          { weekday: 'short', day: '2-digit', month: 'short', year: 'numeric' }
        ),
        items: [],
      });
    }
    byDay.get(key).items.push(item);
  });
  return [...byDay.values()];
});

const selectedItems = computed(() =>
  attachments.value.filter(item => selected.value.has(item.id))
);
const selectedSize = computed(() =>
  selectedItems.value.reduce((sum, item) => sum + (item.file_size || 0), 0)
);
const allSelected = computed(
  () =>
    attachments.value.length > 0 &&
    selected.value.size === attachments.value.length
);
const someSelected = computed(
  () => selected.value.size > 0 && !allSelected.value
);

const confirmLabel = computed(() => {
  if (isDownloading.value) {
    return t('CONVERSATION.DOWNLOAD_ATTACHMENTS.DOWNLOADING', {
      done: progress.value,
      total: selectedItems.value.length,
    });
  }
  return t('CONVERSATION.DOWNLOAD_ATTACHMENTS.CONFIRM', {
    count: selectedItems.value.length,
  });
});

const isInPeriod = (item, value) => {
  if (value === 'ALL') return true;
  const start = new Date();
  start.setHours(0, 0, 0, 0);
  if (value === 'LAST_7_DAYS') start.setDate(start.getDate() - 6);
  if (value === 'LAST_30_DAYS') start.setDate(start.getDate() - 29);
  return item.created_at * 1000 >= start.getTime();
};

const selectPeriod = value => {
  period.value = value;
  selected.value = new Set(
    attachments.value
      .filter(item => isInPeriod(item, value))
      .map(item => item.id)
  );
};

const toggleItem = id => {
  const next = new Set(selected.value);
  if (next.has(id)) next.delete(id);
  else next.add(id);
  selected.value = next;
  period.value = '';
};

const toggleAll = () => {
  if (allSelected.value) {
    selected.value = new Set();
    period.value = '';
  } else {
    selectPeriod('ALL');
  }
};

const toggleGroup = group => {
  const next = new Set(selected.value);
  const allIn = group.items.every(item => next.has(item.id));
  group.items.forEach(item =>
    allIn ? next.delete(item.id) : next.add(item.id)
  );
  selected.value = next;
  period.value = '';
};

const fetchAttachments = async () => {
  const list = [];
  let page = 1;
  let total = Infinity;
  while (list.length < total) {
    // eslint-disable-next-line no-await-in-loop
    const { data } = await axios.get(
      `${ConversationApi.url}/${props.conversationId}/attachments`,
      { params: { page } }
    );
    total = data.meta.total_count;
    if (!data.payload.length) break;
    list.push(...data.payload);
    page += 1;
  }
  return list
    .filter(item => item.data_url && !SKIPPED_TYPES.includes(item.file_type))
    .map((item, index) => ({
      ...item,
      id: `${item.message_id}-${index}`,
      fileName: fileNameFromUrl(item.data_url),
    }))
    .sort((a, b) => a.created_at - b.created_at);
};

const open = async () => {
  attachments.value = [];
  selected.value = new Set();
  period.value = 'ALL';
  progress.value = 0;
  dialogRef.value?.open();
  isLoading.value = true;
  try {
    attachments.value = await fetchAttachments();
    selectPeriod('ALL');
  } catch (error) {
    useAlert(t('CONVERSATION.DOWNLOAD_ATTACHMENTS.LOAD_ERROR'));
  } finally {
    isLoading.value = false;
  }
};

const saveBlob = (blob, name) => {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = name;
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10000);
};

const download = async () => {
  const items = selectedItems.value;
  if (!items.length) return;
  isDownloading.value = true;
  progress.value = 0;
  const used = new Set();
  const files = [];
  const failed = [];
  try {
    // Um por vez para não sobrecarregar o servidor.
    // eslint-disable-next-line no-restricted-syntax
    for (const item of items) {
      try {
        // eslint-disable-next-line no-await-in-loop
        const response = await fetch(item.data_url, {
          credentials: 'same-origin',
        });
        if (!response.ok) throw new Error(String(response.status));
        // eslint-disable-next-line no-await-in-loop
        const buffer = await response.arrayBuffer();
        files.push({
          name: zipName(item, used),
          data: new Uint8Array(buffer),
          date: new Date(item.created_at * 1000),
        });
      } catch (error) {
        failed.push(item.fileName);
      }
      progress.value += 1;
    }
    if (files.length) {
      saveBlob(
        buildZip(files),
        `${t('CONVERSATION.DOWNLOAD_ATTACHMENTS.ZIP_PREFIX')}-${props.conversationId}.zip`
      );
    }
    if (failed.length) {
      useAlert(
        t('CONVERSATION.DOWNLOAD_ATTACHMENTS.PARTIAL_ERROR', {
          count: failed.length,
        })
      );
    } else {
      dialogRef.value?.close();
    }
  } finally {
    isDownloading.value = false;
  }
};

const iconFor = type => {
  if (type === 'video') return 'i-lucide-film';
  if (type === 'audio') return 'i-lucide-audio-lines';
  return 'i-lucide-file-text';
};

const timeOf = ts => {
  const d = new Date(ts * 1000);
  return `${pad(d.getHours())}:${pad(d.getMinutes())}`;
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="xl"
    :title="t('CONVERSATION.DOWNLOAD_ATTACHMENTS.TITLE')"
    :description="
      isLoading
        ? t('CONVERSATION.DOWNLOAD_ATTACHMENTS.LOADING')
        : t('CONVERSATION.DOWNLOAD_ATTACHMENTS.DESCRIPTION', {
            count: attachments.length,
          })
    "
    :confirm-button-label="confirmLabel"
    :disable-confirm-button="!selectedItems.length || isLoading"
    :is-loading="isDownloading"
    @confirm="download"
  >
    <div v-if="attachments.length" class="flex flex-col gap-3">
      <div class="flex flex-wrap gap-2">
        <button
          v-for="value in PERIODS"
          :key="value"
          type="button"
          class="px-3 py-1 text-xs rounded-full border transition-colors"
          :class="
            period === value
              ? 'bg-n-brand text-white border-n-brand'
              : 'border-n-weak text-n-slate-11 hover:bg-n-alpha-2'
          "
          @click="selectPeriod(value)"
        >
          {{ t(`CONVERSATION.DOWNLOAD_ATTACHMENTS.PERIOD.${value}`) }}
        </button>
      </div>

      <label
        class="flex items-center gap-2 text-sm cursor-pointer text-n-slate-12"
      >
        <Checkbox
          :model-value="allSelected"
          :indeterminate="someSelected"
          @change="toggleAll"
        />
        {{
          t('CONVERSATION.DOWNLOAD_ATTACHMENTS.SELECTED', {
            count: selectedItems.length,
            size: formatBytes(selectedSize, 1),
          })
        }}
      </label>

      <div
        class="flex flex-col gap-3 overflow-y-auto max-h-[50vh] pr-1 -mr-1"
      >
        <div v-for="group in groups" :key="group.key" class="flex flex-col">
          <button
            type="button"
            class="sticky top-0 z-10 py-1 text-xs font-medium text-left uppercase bg-n-alpha-3 backdrop-blur text-n-slate-11 hover:text-n-slate-12"
            @click="toggleGroup(group)"
          >
            {{ group.label }}
          </button>
          <label
            v-for="item in group.items"
            :key="item.id"
            class="flex items-center gap-3 px-1 py-1.5 rounded-md cursor-pointer hover:bg-n-alpha-2"
          >
            <Checkbox
              :model-value="selected.has(item.id)"
              @change="toggleItem(item.id)"
            />
            <img
              v-if="item.file_type === 'image'"
              :src="item.thumb_url || item.data_url"
              class="object-cover w-10 h-10 rounded shrink-0"
              loading="lazy"
            />
            <span
              v-else
              class="flex items-center justify-center w-10 h-10 rounded shrink-0 bg-n-alpha-2"
            >
              <span :class="iconFor(item.file_type)" class="size-5" />
            </span>
            <span class="flex-1 min-w-0 text-sm truncate text-n-slate-12">
              {{ item.fileName }}
            </span>
            <span class="text-xs shrink-0 text-n-slate-11">
              {{ timeOf(item.created_at) }}
              <template v-if="item.file_size">
                · {{ formatBytes(item.file_size, 1) }}
              </template>
            </span>
          </label>
        </div>
      </div>
    </div>
  </Dialog>
</template>
