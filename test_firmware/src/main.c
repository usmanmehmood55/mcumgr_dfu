/* SPDX-License-Identifier: Apache-2.0 */

#include <zephyr/logging/log.h>
#include <zephyr/mgmt/mcumgr/mgmt/callbacks.h>
#include <zephyr/mgmt/mcumgr/grp/img_mgmt/img_mgmt_callbacks.h>
#include <zephyr/sys/util.h>

LOG_MODULE_REGISTER(mcumgr_demo);

void start_smp_bluetooth_adverts(void);

static enum mgmt_cb_return dfu_event(uint32_t event, enum mgmt_cb_return prev_status,
				     int32_t *rc, uint16_t *group, bool *abort_more,
				     void *data, size_t data_size)
{
	ARG_UNUSED(prev_status);
	ARG_UNUSED(rc);
	ARG_UNUSED(group);
	ARG_UNUSED(abort_more);
	ARG_UNUSED(data);
	ARG_UNUSED(data_size);

	switch (event) {
	case MGMT_EVT_OP_IMG_MGMT_DFU_STARTED:
		LOG_INF("DFU upload started");
		break;
	case MGMT_EVT_OP_IMG_MGMT_DFU_PENDING:
		LOG_INF("DFU upload complete; awaiting image activation");
		break;
	case MGMT_EVT_OP_IMG_MGMT_DFU_STOPPED:
		LOG_WRN("DFU upload stopped");
		break;
	}

	return MGMT_CB_OK;
}

static struct mgmt_callback dfu_callback = {
	.callback = dfu_event,
	.event_id = MGMT_EVT_OP_IMG_MGMT_DFU_STARTED |
		    MGMT_EVT_OP_IMG_MGMT_DFU_PENDING |
		    MGMT_EVT_OP_IMG_MGMT_DFU_STOPPED,
};

int main(void)
{
	LOG_INF("Starting MCUmgr demo (version: %s)", CONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION);
	mgmt_callback_register(&dfu_callback);
	start_smp_bluetooth_adverts();
	return 0;
}
