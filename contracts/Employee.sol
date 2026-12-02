// SPDX-License-Identifier: GPL-3.0

pragma solidity >=0.8.2 <0.9.0;

import {FreelanceProfile, EmployeeProfile, CreateJobListingInput, JobListing} from './types/EmployeeTypes.sol';

contract DeWork {

    address initialOwner;

    EmployeeProfile[] employeeProfiles;
    FreelanceProfile[] freelanceProfiles;


    mapping(uint256=>address) public employerIdToAddress;
    mapping(uint256=>address) public freelanceIdToAddress;


    event EmployeeProfileRegistered(uint256 employerId,address caller);
    event FreelanceProfileRegistered(uint256 freelanceId,address caller);
    
    error DeWork_IncorrectJobCreationFee(uint256 expectedFee,uint256 actualFee);

    constructor (address _initialOwner) {
        initialOwner = _initialOwner;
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

    function getCreatedJobList(uint256 employerId) public view returns(uint256){
        return employeeProfiles[employerId].jobListing.length;
    }

    function createJobListing(
       uint employerId,
       CreateJobListingInput calldata jobListingInput
        ) external payable {
        uint256 fixedPriceForJob = jobListingInput.fixedPriceInWei;
        
        if(msg.value != fixedPriceForJob){
            revert DeWork_IncorrectJobCreationFee(fixedPriceForJob,msg.value);
        }

        EmployeeProfile storage employerProfile = _getEmployerProfile(employerId);

        uint256 jobId = getCreatedJobList(employerId);

        JobListing memory newJob = JobListing({
            id:jobId,
            title:jobListingInput.title,
            description:jobListingInput.jobDescription,
            deadlineTimestamp: jobListingInput.deadline,
            isOpen:true,
            fixedPriceInWei:jobListingInput.fixedPriceInWei,
            hiredFreelanceId:0,
            hasHiredFreelancer:false,
            isPaid:false
        });

        employerProfile.jobListing.push(newJob);
        employeeProfiles[employerId].jobListing.push(newJob);
    }
}