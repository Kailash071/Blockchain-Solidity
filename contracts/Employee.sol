// SPDX-License-Identifier: GPL-3.0

pragma solidity >=0.8.2 <0.9.0;

import {FreelanceProfile, EmployeeProfile, CreateJobListingInput, JobListing} from './types/EmployeeTypes.sol';

contract DeWork {
    uint256 constant public  LATE_PENALTY_BPS_PER_DAY = 500;
    uint256 constant public BPS_DENOMINATOR = 10000;
    uint256 connectFee;
    address public owner;

    EmployeeProfile[] employeeProfiles;
    FreelanceProfile[] freelanceProfiles;


    mapping(uint256=>address) public employerIdToAddress;
    mapping(uint256=>address) public freelanceIdToAddress;
    mapping(uint256=>uint256) public employerBalance;

    event EmployeeProfileRegistered(uint256 employerId,address caller);
    event FreelanceProfileRegistered(uint256 freelanceId,address caller);
    
    error DeWork_IncorrectJobCreationFee(uint256 expectedFee,uint256 actualFee);
    error DeWork_JobClosed(uint256 jobId);
    error DeWork_UnauthorizedEmployer(uint employerId,address caller);
    error DeWork_UnauthorizedFreelancer(uint freelancerId,address caller);
    error DeWork_InvalidJobId(uint jobId, uint employerId);
    error DeWork_NotEnoughBalance(uint employerId,uint256 employerBalance);
    error DeWork_FreelancerIdMisMatch(uint expectedFreelancerId,uint freelancerId);
    error DeWork_JobAlreadyPaid(uint jobId);
    error DeWork_PaymentFreelancerFailed(address freelancer,uint256 amountSent);
    error DeWork_NotAuthorizedOwner();
    error DeWork_TransactionFailed(uint256 employerId);

    constructor (address _owner) {
        owner = _owner;
    }

    modifier onlyAuthorizedEmployer(uint256 employerId){
        address employer = employerIdToAddress[employerId];
        if( employer != msg.sender || employer == address(0)){
            revert DeWork_UnauthorizedEmployer(employerId,msg.sender);
        }
        _;
    }

    modifier validateFreelanceId(uint freelancerId){
        if(freelancerId >= getFreelanceLength() || freelanceIdToAddress[freelancerId] == address(0)){
            revert DeWork_UnauthorizedFreelancer(freelancerId,msg.sender); 
        }
        _;
    }

    modifier validateJobId(uint256 jobId,uint256 employerId){
        if(jobId >= getNumberOfCreatedJobList(employerId)){
            revert DeWork_InvalidJobId(jobId,employerId);
        }
        _;
    }

    modifier  onlyAuthorizedOwner(address newOwner){
        if(owner != msg.sender){
            revert DeWork_NotAuthorizedOwner();
        }
        _;
    }

    function getFreelanceLength() public view returns(uint256) {
        return freelanceProfiles.length;
    }
    function getEmployeeLength() public view returns(uint256) {
        return employeeProfiles.length;
    }
    function registerEmployeeProfile(
        string calldata name,
        bool isHiring
    ) public {

        uint256 employerId = getEmployeeLength();

       EmployeeProfile memory employeeProfile = EmployeeProfile({
            id: employerId,
            name:name,
            wallet:msg.sender,
            isHiring:isHiring,
            jobListing: new JobListing[](0)
        });

        employeeProfiles.push(employeeProfile);
        employerIdToAddress[employerId] = msg.sender;

        emit EmployeeProfileRegistered(employerId,msg.sender);
    }

    function registerFreelanceProfile(
        string calldata name,
        bool isAvailableHire,
        uint8 experienceYears,
        uint256 hourlyRateWei
    ) public {

        uint256 freelancerId = getFreelanceLength();

       FreelanceProfile memory freelanceProfile = FreelanceProfile({
            id: freelancerId,
            name:name,
            wallet:msg.sender,
            experienceYears:experienceYears,
            isAvailableHire:isAvailableHire,
            hourlyRateWei:hourlyRateWei
        });

        freelanceProfiles.push(freelanceProfile);
        employerIdToAddress[freelancerId] = msg.sender;

        emit EmployeeProfileRegistered(freelancerId,msg.sender);
    }

    function getAllEmployeeProfiles() public view returns(EmployeeProfile[] memory){
        return employeeProfiles;
    }
     function getAllFreelanceProfiles() public view returns(FreelanceProfile[] memory){
        return freelanceProfiles;
    }

    function _getEmployerProfile(uint256 employerId) internal view returns(EmployeeProfile storage){
        return employeeProfiles[employerId];
    }

    function getNumberOfCreatedJobList(uint256 employerId) public view returns(uint256){
        return employeeProfiles[employerId].jobListing.length;
    }

    function getJobList(uint256 employerId) external view returns(JobListing[] memory){
        return employeeProfiles[employerId].jobListing;
    }

    function createJobListing(
       uint employerId,
       CreateJobListingInput calldata jobListingInput
        ) external payable onlyAuthorizedEmployer(employerId) {
        uint256 fixedPriceForJob = jobListingInput.fixedPriceInWei;
        
        if(msg.value != fixedPriceForJob){
            revert DeWork_IncorrectJobCreationFee(fixedPriceForJob,msg.value);
        }

        EmployeeProfile storage employerProfile = _getEmployerProfile(employerId);

        uint256 jobId = getNumberOfCreatedJobList(employerId);

        JobListing memory newJob = JobListing({
            id:jobId,
            title:jobListingInput.title,
            description:jobListingInput.jobDescription,
            deadlineTimestamp: block.timestamp + jobListingInput.deadline,
            isOpen:true,
            fixedPriceInWei:jobListingInput.fixedPriceInWei,
            hiredFreelanceId:0,
            hasHiredFreelancer:false,
            isPaid:false
        });
        employerBalance[employerId] += jobListingInput.fixedPriceInWei;
        employerProfile.jobListing.push(newJob);
        // employeeProfiles[employerId].jobListing.push(newJob);
    }

    function _getJob(uint256 employerId, uint256 jobId) internal view  returns(JobListing storage) {
        return employeeProfiles[employerId].jobListing[jobId];
    }

    function _requireJobIsOpen(JobListing memory job) internal pure{
        if(job.isOpen != true){
            revert DeWork_JobClosed(job.id);
        }
    }

    function hireFreelancer(uint256 employerId, uint freelancerId, uint256 jobId) public onlyAuthorizedEmployer(employerId) validateFreelanceId(freelancerId) validateJobId(jobId,employerId) {    
        JobListing storage  job = _getJob(employerId,jobId);

        _requireJobIsOpen(job);
        job.hiredFreelanceId = freelancerId;
        job.hasHiredFreelancer = true;
        job.isOpen = false;
    }

    function _calculatePayment(uint256 amountToSend,uint256 jobDeadline) internal view returns(uint256){
        if(block.timestamp <= jobDeadline){
            return amountToSend;
        }
        uint delayInCompletion = block.timestamp - jobDeadline;
      
        uint delayInDays = (delayInCompletion + 1 days -1)/1 days;
        uint256 deductionBps = delayInDays * LATE_PENALTY_BPS_PER_DAY;

        if(deductionBps > BPS_DENOMINATOR){
            deductionBps = BPS_DENOMINATOR;
        }

        uint256 deductionAmount = (amountToSend * deductionBps)/LATE_PENALTY_BPS_PER_DAY;
        
        return amountToSend - deductionAmount;
    }

    function _sendPaymentToFreelancer(address freelancer,uint256 amountToSend) internal returns(bool){
        (bool success,) = freelancer.call{value:amountToSend}("");
        if(success == false){
            revert DeWork_PaymentFreelancerFailed(freelancer,amountToSend);
        }
        return success;
    }

    function releaseEscrowPayment(uint employerId,uint256 jobId,uint256 freelancerId) public onlyAuthorizedEmployer(employerId) validateFreelanceId(freelancerId) validateJobId(jobId,employerId) {
        JobListing storage job = _getJob(employerId,jobId);
        uint256 amountToSend = job.fixedPriceInWei;

        if(employerBalance[employerId] < amountToSend){
            revert DeWork_NotEnoughBalance(employerId,employerBalance[employerId]);
        }
        if(freelancerId != job.hiredFreelanceId){
            revert DeWork_FreelancerIdMisMatch(job.hiredFreelanceId,freelancerId);
        }
        if(job.isPaid == true){
            revert DeWork_JobAlreadyPaid(job.id);
        }  

        job.isPaid = true;
        // employerBalance[employerId] = employerBalance[employerId] - amountToSend;
        employerBalance[employerId] -= amountToSend;
        uint256 paymentAmount = _calculatePayment(amountToSend,job.deadlineTimestamp);

        _sendPaymentToFreelancer(freelanceIdToAddress[freelancerId],paymentAmount);
    }

    function modifyOwner(address _newOwner) external onlyAuthorizedOwner(_newOwner) {
        owner = _newOwner;
    }

    function withdrawAmount(uint256 employerId,uint256 withdrawalAmount) external onlyAuthorizedEmployer(employerId) {
        if(employerBalance[employerId] < withdrawalAmount){
            revert DeWork_NotEnoughBalance(employerId,employerBalance[employerId]);
        }
        employerBalance[employerId] -= withdrawalAmount;
        (bool success,) = employerIdToAddress[employerId].call{value:withdrawalAmount}("");
        // require(success == false,"Transfer failed to employer"); //require take more gas than if
        if(success == false){
            revert DeWork_TransactionFailed(employerId);
        }
    }
}