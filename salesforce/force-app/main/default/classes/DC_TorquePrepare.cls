/** Lets Torque prepare an action. It only creates an Approve button. A person decides. */
public with sharing class DC_TorquePrepare {
    public class Request {
        @InvocableVariable(label='Kind' description='book, shop_update, no_answer, open_maintenance or move_case' required=true) public String kind;
        @InvocableVariable(label='About' description='The case number, or for open_maintenance the driver and car') public String about;
        @InvocableVariable(label='Message code' description='The six digits after Message code in the latest user message') public String code;
        @InvocableVariable(label='Detail' description='For book: an open time as yyyy-MM-dd HH:mm. For shop_update: what happened in the shop. For move_case: the name of the rep.') public String detail;
    }
    public class Response { @InvocableVariable(label='Result' description='Whether an Approve button was prepared, or why not') public String result; }
    @InvocableMethod(label='Prepare DriveCue Action' description='Prepares one action for the user to approve. It never carries the action out.' category='DriveCue')
    public static List<Response> run(List<Request> requests) { List<Response> out = new List<Response>(); for (Request q : requests) { Response x = new Response(); x.result = DC_Torque.prepare(q.kind, q.about, q.detail, q.code); out.add(x); } return out; }
}