// Three made-up families for the demo. Safe to run twice: it stops if they already exist.
if ([SELECT COUNT() FROM Account WHERE DC_Plan__c != null] == 0) {
    Id process = [SELECT Id FROM SlaProcess WHERE Name = 'DriveCue First Contact' AND IsActive = true LIMIT 1].Id;
    Map<String, List<String>> homes = new Map<String, List<String>>{
        'Rivera family (made up)|Priority' => new List<String>{ 'Rosa|account owner|46|true|true|America/Chicago|Works at an office Monday to Friday, 9 AM to 5 PM, and can take calls at lunch from 12 to 1. Parks in the office lot, which visitors can use.', 'Leo|driver|16|true|true|America/Chicago|In high school until 3 PM.' },
        'Okafor family (made up)|Standard' => new List<String>{ 'Grace|account owner|41|true|true|America/Chicago|Works nights at a hospital, Monday to Thursday. Leaves home at 6 PM, gets back at 8 AM and sleeps until 3 PM. The car is at home during the day.', 'Sami|authorized adult|43|true|true|America/Chicago|Drives a delivery van 7 AM to 4 PM, Monday to Saturday, and can\'t answer while driving.' },
        'Chen family (made up)|Standard' => new List<String>{ 'Iris|account owner|52|true|true|America/Chicago|Works from home and can answer any time. The car is in the driveway.', 'Dev|driver|20|true|true|America/New_York|College student with classes on Monday and Wednesday from 10 AM to 2 PM. Free at other times. Prefers texts.' } };
    Map<String, List<String>> cars = new Map<String, List<String>>{ 'Rivera' => new List<String>{ 'Blue sedan|Rosa', 'Gray hatchback|Leo' }, 'Okafor' => new List<String>{ 'Red SUV|Grace' }, 'Chen' => new List<String>{ 'White wagon|Iris', 'Silver compact|Dev' } };
    for (String h : homes.keySet()) {
        Account a = new Account(RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('DriveCue_Family').getRecordTypeId(), Name = h.split('\\|')[0], DC_Plan__c = h.split('\\|')[1]); insert a; insert new Entitlement(Name = 'DriveCue car care plan', AccountId = a.Id, SlaProcessId = process, StartDate = Date.today());
        String last = a.Name.split(' ')[0]; Map<String, Id> who = new Map<String, Id>();
        for (String p : homes.get(h)) { List<String> x = p.split('\\|'); Contact c = new Contact(FirstName = x[0], LastName = last, AccountId = a.Id, DC_Role__c = x[1], DC_Age__c = Integer.valueOf(x[2]), DC_Ok_Calls__c = x[3] == 'true', DC_Ok_Texts__c = x[4] == 'true', DC_Time_Zone__c = x[5], Description = x[6]); insert c; who.put(x[0], c.Id); }
        for (String c : cars.get(last)) insert new Asset(Name = c.split('\\|')[0], AccountId = a.Id, ContactId = who.get(c.split('\\|')[1]));
    }
}
// Maintenance dates and miles. Three cars are past due, so they show the check engine light.
Map<String, List<Integer>> care = new Map<String, List<Integer>>{ 'Red SUV' => new List<Integer>{ -21, 61200, 60000 }, 'Blue sedan' => new List<Integer>{ 12, 40650, 40000 }, 'Gray hatchback' => new List<Integer>{ 45, 71000, 75000 }, 'White wagon' => new List<Integer>{ 80, 22000, 25000 }, 'Silver compact' => new List<Integer>{ -5, 33000, 35000 } };
List<Asset> cars = [SELECT Id, Name FROM Asset WHERE Account.DC_Plan__c != null]; for (Asset a : cars) if (care.containsKey(a.Name)) { a.DC_Service_Due__c = Date.today().addDays(care.get(a.Name)[0]); a.DC_Miles__c = care.get(a.Name)[1]; a.DC_Miles_Due__c = care.get(a.Name)[2]; } update cars;
