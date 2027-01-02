// SPDX-License-Identifier: GPL-2.0
/* Test for the ported devfreq suspend/resume change (patch 0003). */
#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/devfreq.h>
#include <linux/devfreq-governor.h>
#include <linux/pm_opp.h>

#define MHZ 1000000UL
static unsigned long ftab[] = { 100 * MHZ, 200 * MHZ, 300 * MHZ };
static unsigned long want, last_set;
static int calls, fail_next, failures;

#define CHECK(c) do { if (c) pr_info("DFTEST ok   %s\n", #c); \
	else { failures++; pr_err("DFTEST FAIL %s (line %d)\n", #c, __LINE__); } } while (0)

static int t_target(struct device *dev, unsigned long *freq, u32 flags)
{
	calls++;
	if (fail_next) { int e = fail_next; fail_next = 0; return e; }
	last_set = *freq;
	return 0;
}
static int t_cur(struct device *dev, unsigned long *freq) { *freq = last_set; return 0; }

static struct devfreq_dev_profile prof1 = {
	.initial_freq = 100 * MHZ, .target = t_target, .get_cur_freq = t_cur,
	.freq_table = ftab, .max_state = 3,
};
static struct devfreq_dev_profile prof2 = {
	.initial_freq = 300 * MHZ, .target = t_target, .get_cur_freq = t_cur,
	.freq_table = ftab, .max_state = 3,
};

static int g_target(struct devfreq *df, unsigned long *freq) { *freq = want; return 0; }
static int g_event(struct devfreq *df, unsigned int ev, void *d) { return 0; }
static struct devfreq_governor tgov = {
	.name = "dftest", .get_target_freq = g_target, .event_handler = g_event,
};

static void upd(struct devfreq *df)
{
	mutex_lock(&df->lock);
	update_devfreq(df);
	mutex_unlock(&df->lock);
}

static struct platform_device *p1, *p2;
static struct devfreq *d1, *d2;

static int __init t_init(void)
{
	int c, r;

	if (devfreq_add_governor(&tgov))
		return -EINVAL;
	p1 = platform_device_register_simple("dftest1", -1, NULL, 0);
	p2 = platform_device_register_simple("dftest2", -1, NULL, 0);
	for (c = 0; c < 3; c++) {
		dev_pm_opp_add(&p1->dev, ftab[c], 0);
		dev_pm_opp_add(&p2->dev, ftab[c], 0);
	}
	want = 100 * MHZ;
	d1 = devfreq_add_device(&p1->dev, &prof1, "dftest", NULL);
	d2 = devfreq_add_device(&p2->dev, &prof2, DEVFREQ_GOV_USERSPACE, NULL);
	if (IS_ERR(d1) || IS_ERR(d2)) { pr_err("DFTEST FAIL add d1=%d d2=%d\n", PTR_ERR_OR_ZERO(d1), PTR_ERR_OR_ZERO(d2)); return -EINVAL; }

	pr_info("DFTEST T1 updates wait while suspended, run at resume\n");
	upd(d1); CHECK(last_set == 100 * MHZ);
	CHECK(devfreq_suspend_device(d1) == 0); CHECK(d1->suspend_count == 1);
	c = calls; want = 200 * MHZ; upd(d1);
	CHECK(calls == c); CHECK(d1->update_pending);
	CHECK(devfreq_resume_device(d1) == 0);
	CHECK(d1->suspend_count == 0); CHECK(last_set == 200 * MHZ); CHECK(!d1->update_pending);

	pr_info("DFTEST T2 suspend_freq, then the pre-suspend freq comes back\n");
	d1->suspend_freq = 100 * MHZ;
	CHECK(devfreq_suspend_device(d1) == 0); CHECK(last_set == 100 * MHZ);
	CHECK(d1->resume_freq == 200 * MHZ);
	CHECK(devfreq_resume_device(d1) == 0); CHECK(last_set == 200 * MHZ);

	pr_info("DFTEST T3 nested suspend and resume\n");
	CHECK(devfreq_suspend_device(d1) == 0); CHECK(devfreq_suspend_device(d1) == 0);
	CHECK(d1->suspend_count == 2);
	c = calls; CHECK(devfreq_resume_device(d1) == 0);
	CHECK(d1->suspend_count == 1); CHECK(calls == c);
	CHECK(devfreq_resume_device(d1) == 0); CHECK(d1->suspend_count == 0);

	pr_info("DFTEST T4 failed resume stays suspended and retries\n");
	CHECK(devfreq_suspend_device(d1) == 0);
	fail_next = -EIO; r = devfreq_resume_device(d1);
	CHECK(r == -EIO); CHECK(d1->suspend_count == 1); CHECK(d1->resume_failed);
	CHECK(devfreq_suspend_device(d1) == 0); CHECK(d1->suspend_count == 1);
	CHECK(!d1->resume_failed);
	want = 300 * MHZ;
	CHECK(devfreq_resume_device(d1) == 0); CHECK(d1->suspend_count == 0);
	CHECK(last_set == 300 * MHZ);

	pr_info("DFTEST T5 extra resume does not go negative\n");
	CHECK(devfreq_resume_device(d1) == 0); CHECK(d1->suspend_count == 0);
	d1->suspend_freq = 0;

	pr_info("DFTEST T6 userspace governor keeps the pre-suspend freq\n");
	d2->suspend_freq = 100 * MHZ; last_set = 300 * MHZ;
	CHECK(devfreq_suspend_device(d2) == 0); CHECK(last_set == 100 * MHZ);
	upd(d2); CHECK(d2->update_pending);
	CHECK(devfreq_resume_device(d2) == 0); CHECK(last_set == 300 * MHZ);

	pr_info("DFTEST RESULT %s (%d failures)\n", failures ? "FAIL" : "PASS", failures);
	return 0;
}

static void __exit t_exit(void)
{
	devfreq_remove_device(d1); devfreq_remove_device(d2);
	platform_device_unregister(p1); platform_device_unregister(p2);
	devfreq_remove_governor(&tgov);
}
module_init(t_init);
module_exit(t_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("devfreq suspend/resume port test");
