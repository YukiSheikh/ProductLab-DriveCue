@IsTest
private class DC_AgentTest {
    /** Gives fixed answers, so these tests check the rules and never call the AI. */
    class Fake extends DC_Agent.Model { List<String> answers; Fake(List<String> a) { answers = a; } public override String ask(String p) { return answers.isEmpty() ? '' : answers.remove(0); } }
    static DC_Agent.Situation sit() {
        return (DC_Agent.Situation) JSON.deserialize('{"id":"T1","now_utc":"2027-01-12T16:00:00+00:00","plan":"Standard","reporter":"Kid","main_driver":"Kid","message":"x","people":[' +
            '{"name":"Owner","role":"account owner","age":45,"notes":"","ok_calls":true,"ok_texts":false,"time_zone":"America/Chicago"},{"name":"Kid","role":"driver","age":16,"notes":"","ok_calls":true,"ok_texts":true,"time_zone":"America/Chicago"},' +
            '{"name":"Adult","role":"driver","age":22,"notes":"","ok_calls":true,"ok_texts":true,"time_zone":"America/New_York"}]}', DC_Agent.Situation.class);
    }
    static String read(String problem, Boolean danger) { return '{"problem":"' + problem + '","danger":' + danger + ',"contact_instead":"","summary":"s"}'; }
    static String plan(String to, String free, String prefers, String parked) { return '{"reason":"r","to":"' + to + '","known":' + (free != '[]') + ',"free":' + (free == '[]' ? '{}' : free) + ',"prefers":"' + prefers + '","parked":"' + parked + '"}'; }
    static String free(String day, String a, String b) { return '{"Tue":[' + (day == 'Tue' ? '"' + a + '-' + b + '"' : '') + '],"Wed":[' + (day == 'Wed' ? '"' + a + '-' + b + '"' : '') + ']}'; }
    static DC_Agent.Result go(DC_Agent.Situation s, List<String> a) { return new DC_Agent(new Fake(a)).run(s); }
    static DC_Agent.Result go(List<String> a) { return go(sit(), a); }
    static void refused(String p, String part) {
        DC_Agent.Result r = go(new List<String>{ read('oil_change', false), p, p });
        Assert.areEqual('person', r.action); Assert.areEqual(2, r.blocked.size()); Assert.isTrue(r.blocked[0].contains(part), r.blocked[0]);
    }
    // It is Tuesday 10:00 in Chicago. The Standard deadline is Wednesday 10:00.
    @IsTest static void picksTheFirstGoodTime() {
        DC_Agent.Result r = go(new List<String>{ read('oil_change', false), plan('Owner', free('Tue', '12:30', '14:00'), 'none', 'home') });
        Assert.areEqual('call', r.action); Assert.areEqual('Owner', r.to); Assert.areEqual('2027-01-12 12:30', r.at_time); Assert.areEqual('mobile_home', r.place); Assert.areEqual('Standard', r.tier);
        Assert.isFalse(r.alert_person); Assert.isFalse(r.message_text.containsIgnoreCase('oil'), 'no case details in the first message');
    }
    @IsTest static void neverOutsideHoursEvenIfTheAiSaysSo() {
        Assert.areEqual('2027-01-13 09:00', go(new List<String>{ read('oil_change', false), plan('Owner', free('Wed', '05:00', '24:00'), 'none', 'no') }).at_time);
        DC_Agent.Situation s = sit(); s.now_utc = '2027-01-13T02:30:00+00:00';      // 20:30 in Chicago, and Urgent has one hour
        Assert.areEqual('no allowed time before the deadline', go(s, new List<String>{ read('brakes', false), plan('Owner', '[]', 'none', 'no') }).why);
    }
    @IsTest static void noGoodTimeMeansContactNowAndAlert() {
        DC_Agent.Situation s = sit(); s.people[0].ok_texts = true;
        DC_Agent.Result r = go(s, new List<String>{ read('brakes', false), plan('Owner', free('Tue', '17:00', '20:00'), 'none', 'home') });
        Assert.areEqual('text', r.action); Assert.areEqual('2027-01-12 10:00', r.at_time); Assert.isTrue(r.alert_person); Assert.areEqual('Urgent', r.tier); Assert.areEqual('shop', r.place, 'big jobs go to the shop');
        Assert.isFalse(go(s, new List<String>{ read('brakes', false), plan('Owner', '[]', 'none', 'no') }).alert_person, 'nothing known is normal, not an alert');
    }
    @IsTest static void permissionDecidesTheChannel() {
        Assert.areEqual('call', go(new List<String>{ read('oil_change', false), plan('Owner', free('Tue', '09:00', '20:00'), 'text', 'no') }).action, 'texts are not allowed');
        DC_Agent.Situation s = sit(); s.people[0].ok_calls = false;
        Assert.areEqual('person', go(s, new List<String>{ read('oil_change', false), plan('Owner', '[]', 'none', 'no') }).action);
    }
    @IsTest static void rulesBlockBadPlans() {
        refused(plan('Kid', '[]', 'none', 'no'), 'under 18'); refused(plan('Adult', '[]', 'none', 'no'), 'car they drive'); refused(plan('Owner', '[]', 'none', 'garage'), 'parked must be'); refused(plan('Stranger', '[]', 'none', 'no'), 'not on the plan');
        refused(plan('Owner', free('Tue', '22:00', '06:00'), 'none', 'no'), 'within one day'); refused(plan('Owner', '"any"', 'none', 'no'), 'for each day'); refused(plan('Owner', '{"Tue":[]}', 'none', 'no'), 'missing Wed');
    }
    @IsTest static void dangerSkipsPlanning() { DC_Agent.Result r = go(new List<String>{ read('other', true) }); Assert.areEqual('person', r.action); Assert.areEqual(1, r.ai_calls); Assert.areEqual('Urgent', r.tier); }
    @IsTest static void brokenAnswersGoToAPerson() { Assert.areEqual('person', go(new List<String>{ 'sorry', 'no' }).action); Assert.areEqual('person', go(new List<String>{ read('oil_change', false), 'x', 'x', 'x', 'x' }).action); }
}
